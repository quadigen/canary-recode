#+build !js
package services
// wire:service global="GitService"

import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import git "../util/git"
import vm "../vm"

import "core:fmt"
import "core:strings"

GitService_Class := classes.Class_Info {
	name   = "GitService",
	parent = &Service_Class,
}

GitService :: struct {
	using service: Service,
}

git_service_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(GitService)
	service.service = Service_Init(&GitService_Class, "GitService", data_model)
	return &service.object
}

git_active_project_path :: proc(service: ^GitService) -> (string, bool) {
	if service == nil || service.data_model == nil || service.data_model.registry == nil {
		return "", false
	}
	descriptor := Find_Service(service.data_model.registry, "Project")
	if descriptor == nil || descriptor.object == nil {
		return "", false
	}
	project := Project_Get_Active(cast(^ProjectService)descriptor.object)
	if project == nil || len(project.path) == 0 {
		return "", false
	}
	return project.path, true
}

git_service_repo :: proc(service: ^GitService) -> (git.Repo, bool) {
	path, ok := git_active_project_path(service)
	if !ok {
		return {}, false
	}
	return git.open(path), true
}

git_service_fail :: proc(L: ^vm.State, message: string) -> (i32, bool) {
	return vm.RaiseError(L, message), true
}

git_result_fail :: proc(L: ^vm.State, prefix: string, result: git.Result) -> (i32, bool) {
	message := result.stderr
	if len(message) == 0 {
		message = result.stdout
	}
	if len(message) > 0 {
		return vm.RaiseError(L, fmt.tprintf("%s: %s", prefix, strings.trim_space(message))), true
	}
	return vm.RaiseError(L, prefix), true
}

git_push_letter :: proc(L: ^vm.State, value: u8) {
	buf := [1]u8{value}
	vm.PushString(L, string(buf[:]))
}

git_service_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	if !vm.ThreadHasSecurityCapability(L, PROJECT_INTERNALS_CAPABILITY) {
		return false
	}
	switch key {
	case "GetStatus",
	     "GetLog",
	     "GetCurrentBranch",
	     "GetBranches",
	     "GetHead",
	     "IsRepository",
	     "Initialize",
	     "Commit",
	     "Stage",
	     "StageAll",
	     "Unstage",
	     "UnstageAll",
	     "Fetch",
	     "Pull",
	     "Push":
		vm.PushUserdataMethod(L, key)
		return true
	}
	return false
}

git_service_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method_name: string,
) -> (
	i32,
	bool,
) {
	service := cast(^GitService)object

	switch method_name {
	case "GetStatus":
		repo, repo_ok := git_service_repo(service)
		if !repo_ok {
			return git_service_fail(L, "GitService:GetStatus: no active project")
		}
		if !git.is_repo(repo) {
			return git_service_fail(L, "GitService:GetStatus: not a git repository")
		}
		entries, status_ok := git.status(repo)
		if !status_ok {
			return git_service_fail(L, "GitService:GetStatus: git status failed")
		}
		defer git.destroy_status(entries)
		vm.NewTable(L, len(entries), 0)
		for entry, index in entries {
			vm.NewTable(L, 0, 3)
			vm.PushString(L, entry.path)
			vm.SetField(L, -2, "path")
			git_push_letter(L, entry.index)
			vm.SetField(L, -2, "index")
			git_push_letter(L, entry.worktree)
			vm.SetField(L, -2, "worktree")
			vm.SetArrayValue(L, -2, index + 1)
		}
		return 1, true

	case "GetLog":
		repo, repo_ok := git_service_repo(service)
		if !repo_ok {
			return git_service_fail(L, "GitService:GetLog: no active project")
		}
		if !git.is_repo(repo) {
			return git_service_fail(L, "GitService:GetLog: not a git repository")
		}
		max_count := int(vm.ArgOptionalNumber(L, 2, 50))
		commits, log_ok := git.log(repo, max_count)
		if !log_ok {
			return git_service_fail(L, "GitService:GetLog: git log failed")
		}
		defer git.destroy_commits(commits)
		vm.NewTable(L, len(commits), 0)
		for commit, index in commits {
			vm.NewTable(L, 0, 5)
			vm.PushString(L, commit.hash)
			vm.SetField(L, -2, "hash")
			vm.PushString(L, commit.author)
			vm.SetField(L, -2, "author")
			vm.PushString(L, commit.email)
			vm.SetField(L, -2, "email")
			vm.PushString(L, commit.date)
			vm.SetField(L, -2, "date")
			vm.PushString(L, commit.subject)
			vm.SetField(L, -2, "subject")
			vm.SetArrayValue(L, -2, index + 1)
		}
		return 1, true

	case "GetCurrentBranch":
		repo, repo_ok := git_service_repo(service)
		if !repo_ok {
			return git_service_fail(L, "GitService:GetCurrentBranch: no active project")
		}
		branch, branch_ok := git.current_branch(repo)
		if !branch_ok {
			vm.PushString(L, "")
		} else {
			defer delete(branch)
			vm.PushString(L, branch)
		}
		return 1, true

	case "GetBranches":
		repo, repo_ok := git_service_repo(service)
		if !repo_ok {
			return git_service_fail(L, "GitService:GetBranches: no active project")
		}
		names, branches_ok := git.branches(repo)
		if !branches_ok {
			return git_service_fail(L, "GitService:GetBranches: git branch failed")
		}
		defer git.destroy_lines(names)
		vm.NewTable(L, len(names), 0)
		for name, index in names {
			vm.PushString(L, name)
			vm.SetArrayValue(L, -2, index + 1)
		}
		return 1, true

	case "GetHead":
		repo, repo_ok := git_service_repo(service)
		if !repo_ok {
			return git_service_fail(L, "GitService:GetHead: no active project")
		}
		head, head_ok := git.head_commit(repo)
		if !head_ok {
			vm.PushNil(L)
		} else {
			defer delete(head)
			vm.PushString(L, head)
		}
		return 1, true

	case "IsRepository":
		repo, repo_ok := git_service_repo(service)
		vm.PushBoolean(L, repo_ok && git.is_repo(repo))
		return 1, true

	case "Initialize":
		repo, repo_ok := git_service_repo(service)
		if !repo_ok {
			return git_service_fail(L, "GitService:Initialize: no active project")
		}
		result := git.init(repo.path, initial_branch = "main")
		defer git.destroy_result(result)
		if !git.success(result) {
			return git_result_fail(L, "GitService:Initialize: git init failed", result)
		}
		vm.PushBoolean(L, true)
		return 1, true

	case "Commit":
		repo, repo_ok := git_service_repo(service)
		if !repo_ok {
			return git_service_fail(L, "GitService:Commit: no active project")
		}
		message := vm.ArgString(L, 2)
		if len(strings.trim_space(message)) == 0 {
			return git_service_fail(L, "GitService:Commit: commit message is required")
		}
		result := git.commit(repo, message)
		defer git.destroy_result(result)
		if !git.success(result) {
			return git_result_fail(L, "GitService:Commit: git commit failed", result)
		}
		vm.PushBoolean(L, true)
		return 1, true

	case "Stage":
		repo, repo_ok := git_service_repo(service)
		if !repo_ok {
			return git_service_fail(L, "GitService:Stage: no active project")
		}
		path := vm.ArgOptionalString(L, 2, "")
		result: git.Result
		if len(path) == 0 {
			result = git.add(repo)
		} else {
			result = git.add(repo, path)
		}
		defer git.destroy_result(result)
		if !git.success(result) {
			return git_result_fail(L, "GitService:Stage: git add failed", result)
		}
		vm.PushBoolean(L, true)
		return 1, true

	case "StageAll":
		repo, repo_ok := git_service_repo(service)
		if !repo_ok {
			return git_service_fail(L, "GitService:StageAll: no active project")
		}
		result := git.add(repo)
		defer git.destroy_result(result)
		if !git.success(result) {
			return git_result_fail(L, "GitService:StageAll: git add failed", result)
		}
		vm.PushBoolean(L, true)
		return 1, true

	case "Unstage":
		repo, repo_ok := git_service_repo(service)
		if !repo_ok {
			return git_service_fail(L, "GitService:Unstage: no active project")
		}
		path := vm.ArgString(L, 2)
		result := git.run({"reset", "--", path}, repo.path)
		defer git.destroy_result(result)
		if !git.success(result) {
			return git_result_fail(L, "GitService:Unstage: git reset failed", result)
		}
		vm.PushBoolean(L, true)
		return 1, true

	case "UnstageAll":
		repo, repo_ok := git_service_repo(service)
		if !repo_ok {
			return git_service_fail(L, "GitService:UnstageAll: no active project")
		}
		result := git.run({"reset"}, repo.path)
		defer git.destroy_result(result)
		if !git.success(result) {
			return git_result_fail(L, "GitService:UnstageAll: git reset failed", result)
		}
		vm.PushBoolean(L, true)
		return 1, true

	case "Fetch":
		repo, repo_ok := git_service_repo(service)
		if !repo_ok {
			return git_service_fail(L, "GitService:Fetch: no active project")
		}
		remote := vm.ArgOptionalString(L, 2, "")
		result := git.fetch(repo, remote)
		defer git.destroy_result(result)
		if !git.success(result) {
			return git_result_fail(L, "GitService:Fetch: git fetch failed", result)
		}
		vm.PushBoolean(L, true)
		return 1, true

	case "Pull":
		repo, repo_ok := git_service_repo(service)
		if !repo_ok {
			return git_service_fail(L, "GitService:Pull: no active project")
		}
		result := git.pull(repo)
		defer git.destroy_result(result)
		if !git.success(result) {
			return git_result_fail(L, "GitService:Pull: git pull failed", result)
		}
		vm.PushBoolean(L, true)
		return 1, true

	case "Push":
		repo, repo_ok := git_service_repo(service)
		if !repo_ok {
			return git_service_fail(L, "GitService:Push: no active project")
		}
		remote := vm.ArgOptionalString(L, 2, "")
		branch := vm.ArgOptionalString(L, 3, "")
		result := git.push(repo, remote, branch)
		defer git.destroy_result(result)
		if !git.success(result) {
			return git_result_fail(L, "GitService:Push: git push failed", result)
		}
		vm.PushBoolean(L, true)
		return 1, true
	}

	return 0, false
}

git_service_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	classes.Object_Destroy(object)
	free(cast(^GitService)object)
}

Register_GitService_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&GitService_Class,
		git_service_construct,
		git_service_destroy,
		creatable = false,
		get = git_service_get,
		parallel_get = git_service_get,
		namecall = git_service_namecall,
		parallel_namecall = git_service_namecall,
		methods = []string {
			"GetStatus",
			"GetLog",
			"GetCurrentBranch",
			"GetBranches",
			"GetHead",
			"IsRepository",
			"Initialize",
			"Commit",
			"Stage",
			"StageAll",
			"Unstage",
			"UnstageAll",
			"Fetch",
			"Pull",
			"Push",
		},
	)
}
