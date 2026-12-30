#+build !js
package main

import "core:bufio"
import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:slice"
import "core:strings"
import "core:terminal"

import services "engine/services"

Cli_Extension :: struct {
	command:          string,
	arguments:        [dynamic]string,
	json:             bool,
	yes:              bool,
	check:            bool,
	allow_unverified: bool,
	server:           string,
	from:             string,
}

Cli_Extension_Command :: struct {
	name:    string,
	usage:   string,
	text:    string,
	minimum: int,
	maximum: int,
	flags:   string,
}

CLI_EXTENSION_COMMANDS := [?]Cli_Extension_Command {
	{"list", "[PROJECT]", "List installed extensions, or the ones a project uses", 0, 1, "--json"},
	{"info", "ID|FILE.zip", "Describe an extension", 1, 1, "--json"},
	{"search", "[TEXT]", "Search the marketplace", 0, 1, "--json --server"},
	{"install", "FILE.zip|OWNER/NAME[@VERSION]", "Install on this computer", 1, 1, "--allow-unverified --server"},
	{"uninstall", "ID", "Remove it from this computer, with its settings and approvals", 1, 1, ""},
	{"update", "[ID]", "Update extensions from the marketplace", 0, 1, "--check --json --allow-unverified --server"},
	{"add", "PROJECT ID|FILE.zip|OWNER/NAME[@VERSION]", "Approve an extension and turn it on in a project", 2, 2, "--yes --allow-unverified --server"},
	{"remove", "PROJECT ID", "Turn an extension off in a project", 2, 2, ""},
	{"approve", "PROJECT [ID]", "Approve new or changed extensions a project uses", 1, 2, "--yes"},
	{"restore", "PROJECT", "Install every extension a project uses", 1, 1, "--from --yes --allow-unverified --server"},
	{"settings", "ID [KEY [VALUE]]", "Show or change an extension's settings", 1, 3, "--json"},
}

CLI_EXTENSION_FLAGS := [?]Cli_Flag {
	{"--yes", "", .Other, "Approve without asking"},
	{"--check", "", .Other, "Only report updates"},
	{"--json", "", .Other, "Print JSON"},
	{"--from", "FOLDER", .Other, "Look for extension ZIP files here first"},
	{"--allow-unverified", "", .Other, "Accept files that can't be checked against a hash"},
	{"--server", "URL", .Other, "Use another marketplace"},
}

cli_extension_usage :: proc() {
	fmt.println("Usage: kinemium extension COMMAND [arguments] [flags]\n\nManages native extensions. It shares its data with the editor and never runs an\nextension's code.\n\nCommands:")
	for command in CLI_EXTENSION_COMMANDS {
		label := fmt.tprintf("%s %s", command.name, command.usage)
		if len(label) > 32 {
			fmt.printf("  %s\n  %-32s  %s\n", label, "", command.text)
		} else {
			fmt.printf("  %-32s  %s\n", label, command.text)
		}
	}
	fmt.println("\nFlags:")
	cli_print_flags(CLI_EXTENSION_FLAGS[:], .Other)
}

cli_problem :: proc(format: string, arguments: ..any) -> int {
	fmt.eprintf(format, ..arguments)
	fmt.eprintln()
	return 1
}

cli_extension :: proc(args: []string) -> int {
	context.allocator = context.temp_allocator
	if len(args) == 0 || args[0] == "help" {
		cli_extension_usage()
		return 0 if len(args) > 0 else CLI_USAGE_EXIT_CODE
	}
	options := Cli_Extension{command = args[0]}
	command: Cli_Extension_Command
	for candidate in CLI_EXTENSION_COMMANDS {
		if candidate.name == args[0] {command = candidate}
	}
	if command.name == "" {
		cli_fail("Unknown command: extension %s. Run kinemium help extension to see them all", args[0])
	}
	plain := false
	for index := 1; index < len(args); index += 1 {
		arg := args[index]
		if arg == "--" && !plain {
			plain = true
			continue
		}
		if plain || !strings.has_prefix(arg, "--") {
			append(&options.arguments, arg)
			continue
		}
		flag, known := cli_find_flag(CLI_EXTENSION_FLAGS[:], arg)
		if !known || !slice.contains(strings.split(command.flags, " "), arg) {
			cli_fail("kinemium extension %s doesn't take %s", command.name, arg)
		}
		value := ""
		if flag.value != "" {
			index += 1
			if index >= len(args) {cli_fail("%s needs a value", arg)}
			value = args[index]
		}
		switch arg {
		case "--yes":
			options.yes = true
		case "--check":
			options.check = true
		case "--json":
			options.json = true
		case "--allow-unverified":
			options.allow_unverified = true
		case "--server":
			options.server = value
		case "--from":
			options.from = value
		}
	}
	if len(options.arguments) < command.minimum || len(options.arguments) > command.maximum {
		cli_fail("Usage: kinemium extension %s %s", command.name, command.usage)
	}
	first := options.arguments[0] if len(options.arguments) > 0 else ""
	second := options.arguments[1] if len(options.arguments) > 1 else ""
	switch command.name {
	case "list":
		if first != "" {return cli_extension_list_project(options, cli_extension_project(first))}
		return cli_extension_list(options)
	case "info":
		return cli_extension_info(options, first)
	case "search":
		return cli_extension_search(options, first)
	case "install":
		opened, message := cli_extension_open(options, first)
		if message != "" {return cli_problem("Could not install %s: %s", first, message)}
		defer services.native_extension_package_close(opened)
		if problem := services.native_extension_package_install(opened); problem != "" {
			return cli_problem("Could not install %s: %s", first, problem)
		}
		fmt.printf("Installed %s %s\n", opened.manifest.id, opened.manifest.version)
		fmt.printf("Turn it on in a project with: kinemium extension add PROJECT %s\n", opened.manifest.id)
		return 0
	case "uninstall":
		if problem := services.native_extension_uninstall_files(first); problem != "" {
			return cli_problem("Could not uninstall %s: %s", first, problem)
		}
		fmt.printf("Uninstalled %s\n", first)
		return 0
	case "update":
		return cli_extension_update(options, first)
	case "add":
		return cli_extension_add(options, cli_extension_project(first), second)
	case "remove":
		project := cli_extension_project(first)
		if !slice.contains(cli_extension_ids(project), second) {
			return cli_problem("This project doesn't use %s", second)
		}
		if problem := services.native_extension_disable(project, second); problem != "" {
			return cli_problem("Could not remove %s: %s", second, problem)
		}
		fmt.printf("Turned off %s in %s. It's still installed.\n", second, cli_game_name(project))
		return 0
	case "approve":
		return cli_extension_approve(options, cli_extension_project(first), second)
	case "restore":
		return cli_extension_restore(options, cli_extension_project(first))
	case "settings":
		return cli_extension_settings(options)
	}
	return CLI_USAGE_EXIT_CODE
}

cli_extension_project :: proc(path: string) -> string {
	if !os.is_directory(path) {cli_fail("%s isn't a project folder", path)}
	cli_check_game(path)
	return cli_absolute(path)
}

cli_extension_ids :: proc(project: string) -> []string {
	ids, ok := services.native_plugin_project_enabled_ids(project)
	if !ok {
		fmt.eprintln("This project's .kinemium/native-extensions.json is damaged or unreadable")
		os.exit(1)
	}
	return ids[:]
}

cli_extension_is_file :: proc(text: string) -> bool {
	return strings.has_suffix(strings.to_lower(text), ".zip")
}

cli_extension_open :: proc(
	options: Cli_Extension,
	text: string,
	expected := "",
) -> (
	opened: services.Native_Extension_Package,
	message: string,
) {
	if cli_extension_is_file(text) {
		opened, message = services.native_extension_package_open(cli_absolute(text))
		if message == "" && expected != "" && opened.digest != expected {
			message = "The file doesn't match the one this project recorded."
		}
		return
	}
	namespace, name, version, ok := services.native_extension_split_reference(text)
	if !ok {return opened, "Give a ZIP file or a marketplace package such as owner/name."}
	return services.native_extension_download(
		services.native_extension_marketplace(options.server),
		namespace,
		name,
		version,
		expected,
		options.allow_unverified,
	)
}

cli_extension_print_json :: proc(value: json.Value) -> int {
	encoded, marshal_error := json.marshal(value, {spec = .JSON, pretty = true, sort_maps_by_key = true})
	if marshal_error != nil {return cli_problem("Could not write the result as JSON")}
	fmt.println(string(encoded))
	return 0
}

cli_extension_strings :: proc(values: []string) -> json.Array {
	array := make(json.Array)
	for value in values {append(&array, json.String(value))}
	return array
}

cli_extension_languages :: proc(manifest: services.Native_Plugin_Manifest) -> []string {
	names: [dynamic]string
	for language in manifest.languages {append(&names, language.name)}
	return names[:]
}

cli_extension_object :: proc(manifest: services.Native_Plugin_Manifest) -> json.Object {
	object := make(json.Object)
	object["id"] = json.String(manifest.id)
	object["name"] = json.String(manifest.name)
	object["version"] = json.String(manifest.version)
	object["author"] = json.String(manifest.author)
	object["description"] = json.String(manifest.description)
	object["execution"] = json.String(manifest.execution)
	object["capabilities"] = cli_extension_strings(manifest.capabilities[:])
	object["classes"] = cli_extension_strings(manifest.classes[:])
	object["languages"] = cli_extension_strings(cli_extension_languages(manifest))
	object["platforms"] = cli_extension_strings(services.native_extension_platforms(manifest))
	return object
}

Cli_Installed_Extension :: struct {
	path:     string,
	manifest: services.Native_Plugin_Manifest,
	problem:  string,
}

cli_extension_installed :: proc() -> []Cli_Installed_Extension {
	found: [dynamic]Cli_Installed_Extension
	root, ok := services.native_plugin_extensions_directory()
	if !ok {return nil}
	entries, read_error := os.read_directory_by_path(root, -1, context.allocator)
	if read_error != nil {return nil}
	scan: for entry in entries {
		if strings.has_prefix(entry.name, ".") {continue}
		if !os.is_directory(entry.fullpath) && !strings.has_suffix(entry.name, ".zip") {continue}
		manifest, valid, _ := services.native_plugin_package_manifest(entry.fullpath)
		if !valid {continue}
		for existing in found {
			if existing.manifest.id == manifest.id {continue scan}
		}
		path, resolved, _ := services.native_plugin_resolve_installed(manifest.id)
		if !resolved {continue}
		manifest, valid, _ = services.native_plugin_package_manifest(path)
		if !valid {continue}
		append(
			&found,
			Cli_Installed_Extension{path, manifest, services.native_plugin_archive_warning(path, manifest)},
		)
	}
	slice.sort_by(found[:], proc(a, b: Cli_Installed_Extension) -> bool {
		return a.manifest.id < b.manifest.id
	})
	return found[:]
}

cli_extension_table :: proc(rows: [][]string) {
	widths: [8]int
	for row in rows {
		for cell, column in row {widths[column] = max(widths[column], strings.rune_count(cell))}
	}
	for row in rows {
		builder := strings.builder_make()
		for cell, column in row {
			strings.write_string(&builder, cell)
			if column == len(row) - 1 {break}
			for _ in 0 ..< widths[column] - strings.rune_count(cell) + 2 {
				strings.write_byte(&builder, ' ')
			}
		}
		fmt.println(strings.trim_right_space(strings.to_string(builder)))
	}
}

cli_extension_list :: proc(options: Cli_Extension) -> int {
	installed := cli_extension_installed()
	if options.json {
		array := make(json.Array)
		for extension in installed {
			object := cli_extension_object(extension.manifest)
			object["path"] = json.String(extension.path)
			object["package"] = json.String(
				services.native_plugin_loader_marketplace_package(extension.manifest.id),
			)
			object["problem"] = json.String(extension.problem)
			append(&array, object)
		}
		return cli_extension_print_json(array)
	}
	if len(installed) == 0 {
		fmt.println("No native extensions are installed")
		return 0
	}
	rows: [dynamic][]string
	append(&rows, slice.clone([]string{"ID", "VERSION", "FROM", "NAME"}))
	for extension in installed {
		source := services.native_plugin_loader_marketplace_package(extension.manifest.id)
		if source == "" {source = "file"}
		name := extension.manifest.name
		if extension.problem != "" {name = fmt.tprintf("%s (can't run here: %s)", name, extension.problem)}
		append(&rows, slice.clone([]string{extension.manifest.id, extension.manifest.version, source, name}))
	}
	cli_extension_table(rows[:])
	return 0
}

cli_extension_recorded :: proc(project, id: string) -> (problem: string, same: bool) {
	version, digest := services.native_extension_project_lock(project, id)
	if digest == "" {return "", true}
	current := services.native_extension_installed_digest(id)
	if current == digest {return "", true}
	return fmt.tprintf(
			"The installed files aren't the ones this project recorded (version %s).",
			version,
		),
		false
}

cli_extension_list_project :: proc(options: Cli_Extension, project: string) -> int {
	ids := cli_extension_ids(project)
	array := make(json.Array)
	rows: [dynamic][]string
	append(&rows, slice.clone([]string{"ID", "VERSION", "STATUS"}))
	for id in ids {
		path, state, message := services.native_extension_check(project, id)
		recorded, digest := services.native_extension_project_lock(project, id)
		version := ""
		if path != "" {
			manifest, valid, _ := services.native_plugin_package_manifest(path)
			if valid {version = manifest.version}
		}
		mismatch := ""
		if path != "" {mismatch, _ = cli_extension_recorded(project, id)}
		status := "Ready" if state == .Loaded else message
		if mismatch != "" {status = fmt.tprintf("%s %s", status if state != .Loaded else "Ready.", mismatch)}
		append(&rows, slice.clone([]string{id, version if version != "" else "-", status}))
		object := make(json.Object)
		object["id"] = json.String(id)
		object["version"] = json.String(version)
		object["state"] = json.String(
			"Ready" if state == .Loaded else services.native_extension_state_name(state),
		)
		object["message"] = json.String(message)
		object["recordedVersion"] = json.String(recorded)
		object["recordedSha256"] = json.String(strings.trim_prefix(digest, "sha256:"))
		object["matchesRecorded"] = json.Boolean(path != "" && mismatch == "")
		append(&array, object)
	}
	if options.json {return cli_extension_print_json(array)}
	if len(ids) == 0 {
		fmt.println("This project uses no native extensions")
		return 0
	}
	cli_extension_table(rows[:])
	return 0
}

cli_extension_info :: proc(options: Cli_Extension, text: string) -> int {
	path := text
	if !cli_extension_is_file(text) {
		resolved: bool
		path, resolved, _ = services.native_plugin_resolve_installed(text)
		if !resolved {return cli_problem("%s isn't installed", text)}
	}
	manifest, valid, problem := services.native_plugin_package_manifest(path)
	if !valid {return cli_problem("Could not read %s: %s", text, problem)}
	object := cli_extension_object(manifest)
	digest := ""
	source := ""
	if path == text {
		digest = services.native_extension_file_digest(path)
	} else {
		digest = services.native_extension_installed_digest(manifest.id)
		source = services.native_plugin_loader_marketplace_package(manifest.id)
	}
	object["sha256"] = json.String(strings.trim_prefix(digest, "sha256:"))
	object["package"] = json.String(source)
	object["path"] = json.String(cli_absolute(path))
	if options.json {return cli_extension_print_json(object)}
	fmt.printf("%s %s (%s)\n", manifest.name, manifest.version, manifest.id)
	if manifest.description != "" {fmt.println(manifest.description)}
	cli_extension_describe(manifest)
	cli_extension_line("Classes", strings.join(manifest.classes[:], ", "))
	cli_extension_line("Languages", strings.join(cli_extension_languages(manifest), ", "))
	cli_extension_line("Platforms", strings.join(services.native_extension_platforms(manifest), ", "))
	cli_extension_line("From", source)
	cli_extension_line("SHA-256", strings.trim_prefix(digest, "sha256:"))
	return 0
}

cli_extension_line :: proc(label, value: string) {
	if value != "" {fmt.printf("  %-12s %s\n", label, value)}
}

cli_extension_describe :: proc(manifest: services.Native_Plugin_Manifest) {
	cli_extension_line("Author", manifest.author)
	if manifest.execution == "trusted-in-process" {
		cli_extension_line("Runs", "inside Kinemium, with full access to your account's files and network")
	} else {
		cli_extension_line("Runs", "in its own process")
	}
	cli_extension_line("Permissions", strings.join(manifest.capabilities[:], ", "))
}

cli_extension_search :: proc(options: Cli_Extension, text: string) -> int {
	market := services.native_extension_marketplace(options.server)
	found, message := services.native_extension_search(market, text)
	if message != "" {return cli_problem("Could not search the marketplace: %s", message)}
	array := make(json.Array)
	rows: [dynamic][]string
	append(&rows, slice.clone([]string{"PACKAGE", "DOWNLOADS", "DESCRIPTION"}))
	for entry in found {
		reference := fmt.tprintf(
			"%s/%s",
			services.packages_json_string(entry["namespace"]),
			services.packages_json_string(entry["name"]),
		)
		description := services.packages_json_string(entry["description"])
		downloads := services.packages_json_number(entry["downloadCount"])
		object := make(json.Object)
		object["package"] = json.String(reference)
		object["description"] = json.String(description)
		object["downloads"] = json.Integer(i64(downloads))
		append(&array, object)
		line, _ := strings.replace_all(description, "\n", " ")
		append(&rows, slice.clone([]string{reference, fmt.tprintf("%d", int(downloads)), line}))
	}
	if options.json {return cli_extension_print_json(array)}
	if len(found) == 0 {
		fmt.println("The marketplace has no matching native extensions")
		return 0
	}
	cli_extension_table(rows[:])
	return 0
}

cli_extension_update :: proc(options: Cli_Extension, id: string) -> int {
	installed := cli_extension_installed()
	market := services.native_extension_marketplace(options.server)
	array := make(json.Array)
	failed, matched := false, false
	updates := 0
	for extension in installed {
		if id != "" && extension.manifest.id != id {continue}
		matched = true
		reference := services.native_plugin_loader_marketplace_package(extension.manifest.id)
		namespace, name, version, ok := services.native_extension_split_reference(reference)
		if !ok {
			if id != "" {return cli_problem("%s was installed from a file, so it can't be updated from the marketplace", id)}
			continue
		}
		release, message := services.native_extension_release(market, namespace, name, "")
		if message != "" {
			failed = true
			cli_problem("Could not check %s: %s", extension.manifest.id, message)
			continue
		}
		if release.yanked || !services.native_extension_version_newer(release.version, version) {continue}
		updates += 1
		object := make(json.Object)
		object["id"] = json.String(extension.manifest.id)
		object["package"] = json.String(fmt.tprintf("%s/%s", namespace, name))
		object["installed"] = json.String(version)
		object["latest"] = json.String(release.version)
		append(&array, object)
		if options.check {
			if !options.json {fmt.printf("%s %s -> %s\n", extension.manifest.id, version, release.version)}
			continue
		}
		opened: services.Native_Extension_Package
		opened, message = services.native_extension_download(
			market,
			namespace,
			name,
			release.version,
			"",
			options.allow_unverified,
		)
		if message == "" {
			if opened.manifest.id != extension.manifest.id {
				message = fmt.tprintf("The new version is a different extension, %s.", opened.manifest.id)
			} else {
				message = services.native_extension_package_install(opened)
			}
			services.native_extension_package_close(opened)
		}
		if message != "" {
			failed = true
			cli_problem("Could not update %s: %s", extension.manifest.id, message)
			continue
		}
		if !options.json {
			fmt.printf("Updated %s %s -> %s\n", extension.manifest.id, version, release.version)
		}
	}
	if id != "" && !matched {return cli_problem("%s isn't installed", id)}
	if options.json {
		_ = cli_extension_print_json(array)
	} else if updates == 0 && !failed {
		fmt.println("Everything is up to date")
	} else if updates > 0 && !options.check {
		fmt.println("Projects need your approval for the new files: kinemium extension add PROJECT ID")
	}
	return 1 if failed else 0
}

cli_extension_confirm :: proc(
	options: Cli_Extension,
	project: string,
	manifest: services.Native_Plugin_Manifest,
	command: string,
) -> bool {
	fmt.printf("%s %s (%s)\n", manifest.name, manifest.version, manifest.id)
	cli_extension_describe(manifest)
	if options.yes {return true}
	if !terminal.is_terminal(os.stdin) || !terminal.is_terminal(os.stdout) {
		fmt.eprintf(
			"This needs your approval. To approve it without being asked, run: kinemium extension %s --yes\n",
			command,
		)
		return false
	}
	fmt.printf("Let it run in %s on this computer? [y/N] ", cli_game_name(project))
	reader: bufio.Reader
	bufio.reader_init(&reader, os.to_stream(os.stdin))
	answer, _ := bufio.reader_read_string(&reader, '\n')
	switch strings.to_lower(strings.trim_space(answer)) {
	case "y", "yes":
		return true
	}
	fmt.println("Not approved, so nothing was changed")
	return false
}

cli_extension_quote :: proc(text: string) -> string {
	if !strings.contains_any(text, " '\"$&();<>|*?") {return text}
	return fmt.tprintf("\"%s\"", text)
}

cli_extension_add :: proc(options: Cli_Extension, project, text: string) -> int {
	_ = cli_extension_ids(project)
	command := fmt.tprintf("add %s %s", cli_extension_quote(project), cli_extension_quote(text))
	id := text
	opened: services.Native_Extension_Package
	from_package := cli_extension_is_file(text) || strings.contains_rune(text, '/')
	if from_package {
		message: string
		opened, message = cli_extension_open(options, text)
		if message != "" {return cli_problem("Could not add %s: %s", text, message)}
		id = opened.manifest.id
	}
	defer services.native_extension_package_close(opened)
	manifest := opened.manifest
	fingerprint := ""
	if !from_package {
		path, state, message := services.native_extension_check(project, id)
		if state == .Not_Installed {
			return cli_problem(
				"%s isn't installed. Give its ZIP file or its marketplace package instead, such as owner/name",
				id,
			)
		}
		if state == .Unavailable {return cli_problem("Could not add %s: %s", id, message)}
		manifest, _, _ = services.native_plugin_package_manifest(path)
		fingerprint, _ = services.native_extension_fingerprint(path)
	}
	if !cli_extension_confirm(options, project, manifest, command) {return 1}
	if from_package && services.native_extension_installed_digest(id) != opened.digest {
		if message := services.native_extension_package_install(opened); message != "" {
			return cli_problem("Could not install %s: %s", id, message)
		}
	}
	if message := services.native_extension_enable(project, id, fingerprint); message != "" {
		return cli_problem("Could not add %s: %s", id, message)
	}
	fmt.printf("Turned on %s %s in %s\n", id, manifest.version, cli_game_name(project))
	return 0
}

cli_extension_approve_one :: proc(options: Cli_Extension, project, id: string) -> (code: int) {
	path, state, message := services.native_extension_check(project, id)
	#partial switch state {
	case .Loaded:
		fmt.printf("%s is already approved\n", id)
		return 0
	case .Needs_Approval:
	case .Not_Installed:
		return cli_problem(
			"%s isn't installed. Install it with: kinemium extension restore %s",
			id,
			cli_extension_quote(project),
		)
	case:
		return cli_problem("Could not approve %s: %s", id, message)
	}
	manifest, _, _ := services.native_plugin_package_manifest(path)
	fingerprint, fingerprint_ok := services.native_extension_fingerprint(path)
	if !fingerprint_ok {return cli_problem("Could not read the files of %s", id)}
	if problem, same := cli_extension_recorded(project, id); !same {
		fmt.eprintf("%s: %s\n", id, problem)
	}
	command := fmt.tprintf("approve %s %s", cli_extension_quote(project), id)
	if !cli_extension_confirm(options, project, manifest, command) {return 1}
	if problem := services.native_extension_approve(project, id, fingerprint); problem != "" {
		return cli_problem("Could not approve %s: %s", id, problem)
	}
	fmt.printf("Approved %s %s\n", id, manifest.version)
	return 0
}

cli_extension_approve :: proc(options: Cli_Extension, project, id: string) -> int {
	ids := cli_extension_ids(project)
	if id != "" {
		if !slice.contains(ids, id) {return cli_problem("This project doesn't use %s", id)}
		return cli_extension_approve_one(options, project, id)
	}
	if len(ids) == 0 {fmt.println("This project uses no native extensions")}
	code := 0
	for used in ids {code = max(code, cli_extension_approve_one(options, project, used))}
	return code
}

cli_extension_restore :: proc(options: Cli_Extension, project: string) -> int {
	if options.from != "" && !os.is_directory(options.from) {
		cli_fail("%s isn't a folder", options.from)
	}
	ids := cli_extension_ids(project)
	packages := services.native_extension_project_packages(project)
	failed := false
	waiting := 0
	for id in ids {
		_, digest := services.native_extension_project_lock(project, id)
		path, state, message := services.native_extension_check(project, id)
		current := services.native_extension_installed_digest(id) if path != "" else ""
		if path != "" && (digest == "" || current == digest) {
			fmt.printf("%s is already installed\n", id)
		} else if problem := cli_extension_restore_one(options, id, digest, services.native_plugin_json_string(packages[id]));
		   problem != "" {
			failed = true
			cli_problem("Could not restore %s: %s", id, problem)
			continue
		}
		path, state, message = services.native_extension_check(project, id)
		if state == .Unavailable {
			failed = true
			cli_problem("%s can't run on this computer: %s", id, message)
		} else if state != .Loaded {
			if options.yes {
				if cli_extension_approve_one(options, project, id) != 0 {failed = true}
			} else {
				waiting += 1
			}
		}
	}
	if len(ids) == 0 {fmt.println("This project uses no native extensions")}
	if waiting > 0 {
		fmt.printf(
			"%d of them can't run until you approve them: kinemium extension approve %s\n",
			waiting,
			cli_extension_quote(project),
		)
	}
	return 1 if failed else 0
}

cli_extension_restore_one :: proc(options: Cli_Extension, id, digest, reference: string) -> string {
	opened: services.Native_Extension_Package
	message := ""
	mismatch := false
	if digest == "" && !options.allow_unverified {
		return "This project recorded no hash for it, so the files can't be checked. Add --allow-unverified to install it anyway."
	}
	if options.from != "" {
		found: string
		found, mismatch = services.native_extension_find_archive(options.from, id, digest)
		if found != "" {
			opened, message = cli_extension_open(options, found, digest)
			if message != "" {return message}
		}
	}
	if opened.path == "" {
		if reference == "" {
			if mismatch {return "The ZIP file in that folder isn't the one this project recorded."}
			return "It was added from a file. Put that ZIP file in a folder and add --from FOLDER."
		}
		opened, message = cli_extension_open(options, reference, digest)
		if message != "" {return message}
	}
	defer services.native_extension_package_close(opened)
	if opened.manifest.id != id {
		return fmt.tprintf("The package holds a different extension, %s.", opened.manifest.id)
	}
	message = services.native_extension_package_install(opened)
	if message == "" {fmt.printf("Installed %s %s\n", id, opened.manifest.version)}
	return message
}

cli_extension_settings :: proc(options: Cli_Extension) -> int {
	id := options.arguments[0]
	path, resolved, _ := services.native_plugin_resolve_installed(id)
	if !resolved {return cli_problem("%s isn't installed", id)}
	manifest, valid, problem := services.native_plugin_package_manifest(path)
	if !valid {return cli_problem("Could not read %s: %s", id, problem)}
	if len(options.arguments) == 1 {
		object := make(json.Object)
		rows: [dynamic][]string
		append(&rows, slice.clone([]string{"KEY", "VALUE", "MEANING"}))
		for setting in manifest.settings {
			text, _ := services.native_plugin_setting_json_text(id, setting)
			value, _ := json.parse_string(text, parse_integers = true)
			object[setting.key] = value
			meaning := setting.label
			if len(setting.options) > 0 {
				meaning = fmt.tprintf("%s (%s)", meaning, strings.join(setting.options[:], ", "))
			}
			append(&rows, slice.clone([]string{setting.key, text, meaning}))
		}
		if options.json {return cli_extension_print_json(object)}
		if len(manifest.settings) == 0 {
			fmt.printf("%s has no settings\n", id)
			return 0
		}
		cli_extension_table(rows[:])
		return 0
	}
	key := options.arguments[1]
	for setting in manifest.settings {
		if setting.key != key {continue}
		if len(options.arguments) == 2 {
			text, ok := services.native_plugin_setting_json_text(id, setting)
			if !ok {return cli_problem("Could not read %s", key)}
			value, _ := json.parse_string(text)
			if plain, is_string := value.(json.String); is_string && !options.json {
				text = string(plain)
			}
			fmt.println(text)
			return 0
		}
		text := options.arguments[2]
		if setting.kind == "string" || setting.kind == "select" {
			encoded, _ := json.marshal(text)
			text = string(encoded)
		}
		if stored, message := services.native_plugin_setting_store_from_json(id, setting, text); !stored {
			return cli_problem("Could not change %s: %s", key, message)
		}
		fmt.printf("Set %s\n", key)
		return 0
	}
	return cli_problem("%s has no setting named %s", id, key)
}

cli_extension_project_problem :: proc(project: string, problem: services.Native_Project_Extension) {
	#partial switch problem.state {
	case .Needs_Approval:
		fmt.eprintf(
			"%s needs your approval: %s\nRun: kinemium extension approve %s %s\n",
			problem.id,
			problem.message,
			cli_extension_quote(project),
			problem.id,
		)
	case .Not_Installed:
		fmt.eprintf(
			"%s isn't installed on this computer.\nRun: kinemium extension restore %s\n",
			problem.id,
			cli_extension_quote(project),
		)
	case:
		fmt.eprintf("%s can't run: %s\n", problem.id, problem.message)
	}
}
