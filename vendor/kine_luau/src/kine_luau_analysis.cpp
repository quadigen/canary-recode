#include "lua.h"
#include "Luau/BuiltinDefinitions.h"
#include "Luau/Frontend.h"
#include "Luau/Parser.h"
#include "Luau/Type.h"
#include "Luau/ConstraintSolver.h"
#include "Luau/TypeInfer.h"
#include "Luau/TypePack.h"
#include "Luau/Scope.h"
#include <algorithm>
#include <chrono>
#include <condition_variable>
#include <cstdint>
#include <exception>
#include <span>
#include <cstdio>
#include <functional>
#include <memory>
#include <mutex>
#include <optional>
#include <string>
#include <vector>
#ifdef _WIN32
#include <process.h>
#define NOMINMAX
#include <windows.h>
#else
#include <pthread.h>
#endif
#include "kinemium_api_generated.h"

#include <string_view>
#include <unordered_map>

namespace
{
constexpr std::string_view RootName = "@editor";
constexpr size_t MaxSourceBytes = 512 * 1024;
constexpr size_t MaxTotalBytes = 2 * 1024 * 1024;
constexpr size_t MaxModules = 64;
constexpr size_t MaxResolutions = 512;
constexpr size_t MaxDiagnostics = 100;
constexpr size_t CheckStackBytes = 16 * 1024 * 1024;
constexpr std::chrono::microseconds PollBudget(2000);
constexpr std::chrono::microseconds NextQuestionWait(300);

const std::string& apiDefinitions()
{
    static const std::string text = [] {
        std::string result;
        for (auto chunk : KinemiumDefinitionChunks)
            result.append(chunk);
        return result;
    }();
    return text;
}

struct KinemiumClassLookup final : Luau::MagicFunction
{
    std::span<const std::string_view> names;
    bool optional;
    bool customClasses;

    KinemiumClassLookup(std::span<const std::string_view> names, bool optional = false, bool customClasses = false)
        : names(names), optional(optional), customClasses(customClasses)
    {
    }

    std::optional<Luau::WithPredicate<Luau::TypePackId>> handleOldSolver(
        Luau::TypeChecker&, const Luau::ScopePtr&, const Luau::AstExprCall&, Luau::WithPredicate<Luau::TypePackId>) override
    {
        return std::nullopt;
    }

    bool infer(const Luau::MagicFunctionCallContext& context) override
    {
        if (context.callSite->args.size == 0)
            return false;
        const auto* literal = context.callSite->args.data[0]->as<Luau::AstExprConstantString>();
        if (!literal)
            return false;
        const std::string_view name(literal->value.data, literal->value.size);
        if (customClasses && !context.solver->rootScope->lookupType(std::string(name)))
        {
            asMutable(context.result)->ty.emplace<Luau::BoundTypePack>(context.solver->arena->addTypePack({context.solver->builtinTypes->anyType}));
            return true;
        }
        if (!names.empty() && std::find(names.begin(), names.end(), name) == names.end())
            return false;
        auto type = context.solver->rootScope->lookupType(name == "Animated" && !names.empty() ? "AnimatedImageInstance" : std::string(name));
        if (!type || !type->typeParams.empty() || !type->typePackParams.empty())
            return false;
        auto ty = Luau::follow(type->type);
        if (!Luau::get<Luau::ExternType>(ty))
            return false;
        if (optional)
            ty = Luau::makeOption(context.solver->builtinTypes, *context.solver->arena, ty);
        asMutable(context.result)->ty.emplace<Luau::BoundTypePack>(context.solver->arena->addTypePack({ty}));
        return true;
    }
};

struct KinemiumSelfType final : Luau::MagicFunction
{
    std::optional<Luau::WithPredicate<Luau::TypePackId>> handleOldSolver(
        Luau::TypeChecker&, const Luau::ScopePtr&, const Luau::AstExprCall&, Luau::WithPredicate<Luau::TypePackId>) override
    {
        return std::nullopt;
    }

    bool infer(const Luau::MagicFunctionCallContext& context) override
    {
        if (!context.callSite->self)
            return false;
        auto self = Luau::first(context.arguments);
        if (!self)
            return false;
        auto ty = Luau::follow(*self);
        if (!Luau::get<Luau::ExternType>(ty))
            return false;
        asMutable(context.result)->ty.emplace<Luau::BoundTypePack>(context.solver->arena->addTypePack({ty}));
        return true;
    }
};

struct KinemiumIsA final : Luau::MagicFunction
{
    std::optional<Luau::WithPredicate<Luau::TypePackId>> handleOldSolver(
        Luau::TypeChecker&, const Luau::ScopePtr&, const Luau::AstExprCall&, Luau::WithPredicate<Luau::TypePackId>) override
    {
        return std::nullopt;
    }

    bool infer(const Luau::MagicFunctionCallContext&) override
    {
        return false;
    }

    void refine(const Luau::MagicRefinementContext& context) override
    {
        if (!context.callSite || !context.callSite->self || context.callSite->args.size == 0 || context.discriminantTypes.empty())
            return;
        const auto* literal = context.callSite->args.data[0]->as<Luau::AstExprConstantString>();
        auto discriminant = context.discriminantTypes[0];
        if (!literal || !discriminant)
            return;
        auto type = context.scope->lookupType(std::string(literal->value.data, literal->value.size));
        if (!type || !type->typeParams.empty() || !type->typePackParams.empty())
            return;
        auto ty = Luau::follow(type->type);
        if (!Luau::get<Luau::ExternType>(ty))
            return;
        auto target = Luau::follow(*discriminant);
        if (!Luau::get<Luau::BlockedType>(target))
            return;
        asMutable(target)->ty.emplace<Luau::BoundType>(ty);
    }
};

void attachMagic(Luau::GlobalTypes& globals, const char* className, const char* member, std::shared_ptr<Luau::MagicFunction> magic)
{
    auto type = globals.globalScope->lookupType(className);
    if (!type)
        return;
    if (auto* external = Luau::getMutable<Luau::ExternType>(type->type))
    {
        auto property = external->props.find(member);
        if (property != external->props.end() && property->second.readTy && Luau::get<Luau::FunctionType>(*property->second.readTy))
            Luau::attachMagicFunction(*property->second.readTy, std::move(magic));
    }
}

void attachClassLookup(Luau::GlobalTypes& globals, const char* className, const char* member,
    std::span<const std::string_view> names, bool optional = false)
{
    auto type = globals.globalScope->lookupType(className);
    if (!type)
        return;
    if (auto* external = Luau::getMutable<Luau::ExternType>(type->type))
    {
        auto property = external->props.find(member);
        if (property != external->props.end() && property->second.readTy && Luau::get<Luau::FunctionType>(*property->second.readTy))
            Luau::attachMagicFunction(*property->second.readTy, std::make_shared<KinemiumClassLookup>(names, optional));
    }
}

bool loadKinemiumApi(Luau::Frontend& frontend)
{
    auto result = frontend.loadDefinitionFile(frontend.globals, frontend.globals.globalScope, apiDefinitions(), "@kinemium", false);
    if (!result.success)
    {
        for (const auto& error : result.parseResult.errors)
            std::fprintf(stderr, "[Luau API] %u: %s\n", error.getLocation().begin.line + 1, error.what());
        if (result.module)
            for (const auto& error : result.module->errors)
                std::fprintf(stderr, "[Luau API] %u: %s\n", error.location.begin.line + 1, Luau::toString(error).c_str());
        return false;
    }
    if (auto binding = Luau::tryGetGlobalBinding(frontend.globals, "Instance"))
        if (const auto* table = Luau::get<Luau::TableType>(binding->typeId))
            if (auto it = table->props.find("new"); it != table->props.end() && it->second.readTy)
                Luau::attachMagicFunction(*it->second.readTy, std::make_shared<KinemiumClassLookup>(CREATABLE_INSTANCES, false, true));
    auto& globals = frontend.globals;
    if (auto model = globals.globalScope->lookupType("DataModel"))
        if (auto* external = Luau::getMutable<Luau::ExternType>(model->type))
            for (auto name : SERVICES)
                if (auto type = globals.globalScope->lookupType(std::string(name)))
                    external->props.emplace(std::string(name), Luau::Property::readonly(type->type));
    auto& enumTypes = globals.globalScope->importedTypeBindings["Enum"];
    for (const auto& [name, type] : globals.globalScope->exportedTypeBindings)
        if (name.starts_with("Enum") && name != "Enum" && name != "EnumItem" && !name.ends_with("_INTERNAL"))
            if (Luau::get<Luau::ExternType>(type.type))
                enumTypes.emplace(name.substr(4), type);
    attachClassLookup(frontend.globals, "DataModel", "GetService", SERVICES);
    attachClassLookup(frontend.globals, "DataModel", "FindService", SERVICES, true);
    for (const char* method : {"FindFirstChildOfClass", "FindFirstChildWhichIsA", "FindFirstAncestorOfClass", "FindFirstAncestorWhichIsA", "WaitForChildOfClass"})
        attachClassLookup(frontend.globals, "Instance", method, {}, true);
    attachMagic(frontend.globals, "Instance", "Clone", std::make_shared<KinemiumSelfType>());
    attachMagic(frontend.globals, "Instance", "IsA", std::make_shared<KinemiumIsA>());
    return true;
}

struct ResolveQuestion
{
    std::string context;
    std::string operation;
    std::string argument;
};

struct ResolveAnswer
{
    std::optional<std::string> name;
    std::optional<std::string> source;
};

using ResolveFunction = std::function<ResolveAnswer(const ResolveQuestion&)>;

ResolveAnswer callResolver(lua_State* state, int callback, const ResolveQuestion& question)
{
    if (lua_type(state, callback) != LUA_TFUNCTION)
        return {};
    const int top = lua_gettop(state);
    lua_pushvalue(state, callback);
    lua_pushlstring(state, question.context.data(), question.context.size());
    lua_pushlstring(state, question.operation.data(), question.operation.size());
    lua_pushlstring(state, question.argument.data(), question.argument.size());
    ResolveAnswer answer;
    if (lua_pcall(state, 3, 2, 0) == 0 && lua_type(state, -2) == LUA_TSTRING)
    {
        const int sourceType = lua_type(state, -1);
        size_t nameSize = 0;
        const char* name = lua_tolstring(state, -2, &nameSize);
        if (nameSize > 0 && nameSize <= 256 && (sourceType == LUA_TNIL || sourceType == LUA_TSTRING))
        {
            answer.name.emplace(name, nameSize);
            if (sourceType == LUA_TSTRING)
            {
                size_t size = 0;
                const char* text = lua_tolstring(state, -1, &size);
                answer.source.emplace(text, size);
            }
        }
    }
    lua_settop(state, top);
    return answer;
}

struct EditorResolver final : Luau::FileResolver
{
    ResolveFunction resolve;
    std::unordered_map<std::string, Luau::SourceCode> sources;
    size_t totalBytes;
    size_t resolutions = 0;

    EditorResolver() : totalBytes(0)
    {
    }

    void reset(ResolveFunction nextResolve, std::string_view source)
    {
        resolve = std::move(nextResolve);
        sources.clear();
        totalBytes = source.size();
        resolutions = 0;
        sources.emplace(RootName, Luau::SourceCode{std::string(source), Luau::SourceCode::Module});
    }

    void clear()
    {
        sources.clear();
        resolve = nullptr;
        totalBytes = 0;
        resolutions = 0;
    }

    std::optional<Luau::SourceCode> readSource(const Luau::ModuleName& name) override
    {
        const auto found = sources.find(name);
        if (found == sources.end())
            return std::nullopt;
        return found->second;
    }

    std::optional<Luau::ModuleInfo> resolveModule(
        const Luau::ModuleInfo* context, Luau::AstExpr* expr, const Luau::TypeCheckLimits&) override
    {
        if (!context || !resolve || resolutions++ >= MaxResolutions)
            return std::nullopt;

        std::string_view operation;
        std::string_view argument;
        if (const auto* global = expr->as<Luau::AstExprGlobal>())
        {
            operation = "global";
            argument = global->name.value;
        }
        else if (const auto* member = expr->as<Luau::AstExprIndexName>())
        {
            operation = "member";
            argument = member->index.value;
        }
        else if (const auto* index = expr->as<Luau::AstExprIndexExpr>())
        {
            const auto* name = index->index->as<Luau::AstExprConstantString>();
            if (!name)
                return std::nullopt;
            operation = "member";
            argument = {name->value.data, name->value.size};
        }
        else if (const auto* path = expr->as<Luau::AstExprConstantString>())
        {
            operation = "path";
            argument = {path->value.data, path->value.size};
        }
        else if (const auto* call = expr->as<Luau::AstExprCall>(); call && call->self && call->args.size > 0)
        {
            const auto* method = call->func->as<Luau::AstExprIndexName>();
            const auto* name = call->args.data[0]->as<Luau::AstExprConstantString>();
            if (!method || !name)
                return std::nullopt;
            operation = method->index.value;
            if (operation != "GetService" && operation != "FindFirstChild" && operation != "WaitForChild")
                return std::nullopt;
            argument = {name->value.data, name->value.size};
        }
        else
            return std::nullopt;

        ResolveAnswer answer = resolve({context->name, std::string(operation), std::string(argument)});
        if (!answer.name)
            return std::nullopt;
        std::string name = std::move(*answer.name);
        if (sources.contains(name) || !answer.source)
            return Luau::ModuleInfo{name};
        const size_t size = answer.source->size();
        if (sources.size() >= MaxModules || size > MaxSourceBytes || totalBytes + size > MaxTotalBytes)
            return std::nullopt;
        sources.emplace(name, Luau::SourceCode{std::move(*answer.source), Luau::SourceCode::Module});
        totalBytes += size;
        return Luau::ModuleInfo{std::move(name)};
    }
};

Luau::FrontendOptions analysisOptions()
{
    Luau::FrontendOptions options;
    options.moduleTimeLimitSec = 0.1;
    options.runLintChecks = true;
    options.retainFullTypeGraphs = true;
    return options;
}

struct AnalysisSession
{
    EditorResolver resolver;
    Luau::NullConfigResolver config;
    Luau::Frontend frontend;
    bool initialized;

    AnalysisSession()
        : frontend(Luau::SolverMode::New, &resolver, &config, analysisOptions())
    {
        config.defaultConfig.mode = Luau::Mode::Strict;
        Luau::registerBuiltinGlobals(frontend, frontend.globals);
        initialized = loadKinemiumApi(frontend);
        for (const char* name : {"game", "workspace", "script", "Instance", "Enum", "shared", "task",
                 "Vector2", "Vector3", "CFrame", "Color3", "BrickColor", "UDim", "UDim2", "TweenInfo",
                 "Ray", "Region3", "Rect", "Random", "DateTime", "NumberRange", "NumberSequence",
                 "ColorSequence", "PhysicalProperties", "RaycastParams", "OverlapParams", "warn", "typeof",
                 "IsClient", "IsServer", "IsPlaytest"})
            if (!Luau::tryGetGlobalBinding(frontend.globals, name))
                Luau::addGlobalBinding(frontend.globals, name, frontend.builtinTypes->anyType, "Kinemium");
        Luau::freeze(frontend.globals.globalTypes);
    }

    void clear()
    {
        frontend.clear();
        frontend.clearStats();
        resolver.clear();
    }
};

thread_local std::unique_ptr<AnalysisSession> cachedAnalysis;

bool isInstanceType(Luau::TypeId type)
{
    for (int depth = 0; depth < 64; ++depth)
    {
        const auto* external = Luau::get<Luau::ExternType>(Luau::follow(type));
        if (!external)
            return false;
        if (external->name == "Instance")
            return true;
        if (!external->parent)
            return false;
        type = *external->parent;
    }
    return false;
}

bool isDynamicChildLookup(const Luau::TypeError& error)
{
    const auto* unknown = Luau::get<Luau::UnknownProperty>(error);
    return unknown && isInstanceType(unknown->table);
}

void setInteger(lua_State* state, const char* key, unsigned value)
{
    lua_pushinteger(state, int(value));
    lua_setfield(state, -2, key);
}

struct Diagnostic
{
    Luau::Location location;
    const char* kind;
    std::string message;
    const char* rule = nullptr;
};

std::vector<Diagnostic> collectDiagnostics(const Luau::CheckResult& result)
{
    std::vector<Diagnostic> diagnostics;
    for (const Luau::TypeError& error : result.errors)
    {
        if (error.moduleName != RootName || Luau::get<Luau::UnknownRequire>(error) || isDynamicChildLookup(error) || diagnostics.size() >= MaxDiagnostics)
            continue;
        diagnostics.push_back({error.location, Luau::get<Luau::SyntaxError>(error) ? "Syntax error" : "Type error", Luau::toString(error)});
    }
    for (const Luau::LintWarning& warning : result.lintResult.warnings)
    {
        if (diagnostics.size() >= MaxDiagnostics)
            break;
        diagnostics.push_back({warning.location, "Lint warning", warning.text, Luau::LintWarning::getName(warning.code)});
    }
    return diagnostics;
}

void pushDiagnostics(lua_State* state, const std::vector<Diagnostic>& diagnostics)
{
    lua_createtable(state, int(diagnostics.size()), 0);
    int index = 0;
    for (const Diagnostic& diagnostic : diagnostics)
    {
        lua_newtable(state);
        setInteger(state, "Line", diagnostic.location.begin.line + 1);
        setInteger(state, "Column", diagnostic.location.begin.column + 1);
        setInteger(state, "EndLine", diagnostic.location.end.line + 1);
        setInteger(state, "EndColumn", diagnostic.location.end.column + 1);
        lua_pushstring(state, diagnostic.kind);
        lua_setfield(state, -2, "Kind");
        lua_pushlstring(state, diagnostic.message.data(), diagnostic.message.size());
        lua_setfield(state, -2, "Message");
        if (diagnostic.rule)
        {
            lua_pushstring(state, diagnostic.rule);
            lua_setfield(state, -2, "Rule");
        }
        lua_rawseti(state, -2, ++index);
    }
}

std::optional<std::vector<Diagnostic>> runCheck(
    std::string_view source, ResolveFunction resolve, std::shared_ptr<Luau::FrontendCancellationToken> cancellation = nullptr)
{
    auto analysis = std::move(cachedAnalysis);
    if (!analysis)
        analysis = std::make_unique<AnalysisSession>();
    if (!analysis->initialized)
        return std::nullopt;
    analysis->resolver.reset(std::move(resolve), source);
    Luau::FrontendOptions options = analysis->frontend.options;
    options.cancellationToken = std::move(cancellation);
    auto diagnostics = collectDiagnostics(analysis->frontend.check(std::string(RootName), options));
    analysis->clear();
    cachedAnalysis = std::move(analysis);
    return diagnostics;
}

class CheckThread
{
public:
    explicit CheckThread(std::function<void()> body)
        : body(std::move(body))
    {
#ifdef _WIN32
        handle = reinterpret_cast<HANDLE>(_beginthreadex(nullptr, CheckStackBytes, &CheckThread::run, this, STACK_SIZE_PARAM_IS_A_RESERVATION, nullptr));
        running = handle != nullptr;
#else
        pthread_attr_t attributes;
        if (pthread_attr_init(&attributes) != 0)
            return;
        pthread_attr_setstacksize(&attributes, CheckStackBytes);
        running = pthread_create(&handle, &attributes, &CheckThread::run, this) == 0;
        pthread_attr_destroy(&attributes);
#endif
    }

    void join()
    {
        if (!running)
            return;
#ifdef _WIN32
        WaitForSingleObject(handle, INFINITE);
        CloseHandle(handle);
#else
        pthread_join(handle, nullptr);
#endif
        running = false;
    }

    bool started() const
    {
        return running;
    }

private:
#ifdef _WIN32
    static unsigned __stdcall run(void* self)
#else
    static void* run(void* self)
#endif
    {
        static_cast<CheckThread*>(self)->body();
        return 0;
    }

    std::function<void()> body;
    bool running = false;
#ifdef _WIN32
    HANDLE handle = nullptr;
#else
    pthread_t handle{};
#endif
};

class BackgroundCheck
{
public:
    BackgroundCheck()
    {
        apiDefinitions();
    }

    ~BackgroundCheck()
    {
        {
            std::lock_guard lock(mutex);
            stopping = true;
            cancelCurrent();
        }
        changed.notify_all();
        if (thread)
            thread->join();
    }

    uint32_t begin(std::string_view text)
    {
        std::lock_guard lock(mutex);
        if (!thread)
            thread = std::make_unique<CheckThread>([this] { work(); });
        if (!thread->started())
        {
            thread.reset();
            return 0;
        }
        cancelCurrent();
        if (++latest == 0)
            ++latest;
        source.emplace(text);
        token = std::make_shared<Luau::FrontendCancellationToken>();
        result.reset();
        done = false;
        changed.notify_all();
        return latest;
    }

    const char* poll(lua_State* state, uint32_t id, int callback, std::optional<std::vector<Diagnostic>>& diagnostics)
    {
        const auto deadline = std::chrono::steady_clock::now() + PollBudget;
        std::unique_lock lock(mutex);
        while (id == latest && !done && question)
        {
            const ResolveQuestion asked = *question;
            const uint64_t serial = questionSerial;
            lock.unlock();
            ResolveAnswer reply = callResolver(state, callback, asked);
            lock.lock();
            if (question && questionSerial == serial)
            {
                question.reset();
                answer = std::move(reply);
                changed.notify_all();
            }
            const auto limit = std::min(deadline, std::chrono::steady_clock::now() + NextQuestionWait);
            changed.wait_until(lock, limit, [&] { return id != latest || done || question; });
            if (std::chrono::steady_clock::now() >= deadline)
                break;
        }
        if (id != latest)
            return "Replaced";
        if (!done)
            return "Pending";
        diagnostics = std::move(result);
        result.reset();
        return diagnostics ? "Done" : "Failed";
    }

private:
    void cancelCurrent()
    {
        if (token)
            token->cancel();
        source.reset();
        question.reset();
        answer.reset();
    }

    ResolveAnswer ask(const ResolveQuestion& next, const std::shared_ptr<Luau::FrontendCancellationToken>& cancellation)
    {
        std::unique_lock lock(mutex);
        if (cancellation->requested())
            return {};
        question = next;
        ++questionSerial;
        changed.notify_all();
        changed.wait(lock, [&] { return cancellation->requested() || answer; });
        if (cancellation->requested())
            return {};
        ResolveAnswer reply = std::move(*answer);
        answer.reset();
        return reply;
    }

    void work()
    {
        std::unique_lock lock(mutex);
        while (true)
        {
            changed.wait(lock, [&] { return stopping || source; });
            if (stopping)
                return;
            const std::string text = std::move(*source);
            source.reset();
            const uint32_t id = latest;
            const auto cancellation = token;
            lock.unlock();
            std::optional<std::vector<Diagnostic>> diagnostics;
            try
            {
                diagnostics = runCheck(text, [&](const ResolveQuestion& next) { return ask(next, cancellation); }, cancellation);
            }
            catch (const std::exception& error)
            {
                std::fprintf(stderr, "[Luau] type check failed: %s\n", error.what());
            }
            lock.lock();
            if (id == latest)
            {
                result = std::move(diagnostics);
                done = true;
                changed.notify_all();
            }
        }
    }

    std::mutex mutex;
    std::condition_variable changed;
    std::unique_ptr<CheckThread> thread;
    std::shared_ptr<Luau::FrontendCancellationToken> token;
    std::optional<std::string> source;
    std::optional<ResolveQuestion> question;
    std::optional<ResolveAnswer> answer;
    std::optional<std::vector<Diagnostic>> result;
    uint64_t questionSerial = 0;
    uint32_t latest = 0;
    bool done = false;
    bool stopping = false;
};

BackgroundCheck& backgroundCheck()
{
    static BackgroundCheck instance;
    return instance;
}
}

extern "C" int kine_luau_typecheck(lua_State* state, const char* text, size_t size, int callback)
{
    if (size > MaxSourceBytes)
        return 0;

    const int top = lua_gettop(state);
    const int resolver = lua_absindex(state, callback);
    try
    {
        auto diagnostics = runCheck(std::string_view(text, size), [state, resolver](const ResolveQuestion& question) {
            return callResolver(state, resolver, question);
        });
        if (!diagnostics)
            return 0;
        pushDiagnostics(state, *diagnostics);
        return 1;
    }
    catch (...)
    {
        lua_settop(state, top);
        return 0;
    }
}

extern "C" uint32_t kine_luau_typecheck_begin(const char* text, size_t size)
{
    if (size > MaxSourceBytes)
        return 0;
    return backgroundCheck().begin(std::string_view(text, size));
}

extern "C" int kine_luau_typecheck_poll(lua_State* state, uint32_t id, int callback)
{
    std::optional<std::vector<Diagnostic>> diagnostics;
    const char* status = backgroundCheck().poll(state, id, lua_absindex(state, callback), diagnostics);
    lua_pushstring(state, status);
    if (diagnostics)
        pushDiagnostics(state, *diagnostics);
    else
        lua_pushnil(state);
    return 2;
}

extern "C" int kine_luau_api_definitions(lua_State* state)
{
    const auto& text = apiDefinitions();
    lua_pushlstring(state, text.data(), text.size());
    return 1;
}

extern "C" int kine_luau_exported_types(lua_State* state, const char* text, size_t size)
{
    if (size > MaxSourceBytes)
        return 0;
    const int top = lua_gettop(state);
    try
    {
        Luau::Allocator allocator;
        Luau::AstNameTable names(allocator);
        auto parsed = Luau::Parser::parse(text, size, names, allocator);
        lua_newtable(state);
        int index = 0;
        if (parsed.root)
        {
            for (const Luau::AstStat* statement : parsed.root->body)
            {
                const char* name = nullptr;
                if (const auto* alias = statement->as<Luau::AstStatTypeAlias>(); alias && alias->exported)
                    name = alias->name.value;
                else if (const auto* fn = statement->as<Luau::AstStatTypeFunction>(); fn && fn->exported && !fn->hasErrors)
                    name = fn->name.value;
                if (!name)
                    continue;
                lua_pushstring(state, name);
                lua_rawseti(state, -2, ++index);
            }
        }
        return 1;
    }
    catch (...)
    {
        lua_settop(state, top);
        return 0;
    }
}

extern "C" int kine_luau_lint_rules(lua_State* state)
{
    lua_newtable(state);
    for (int i = 1; i < Luau::LintWarning::Code__Count; ++i)
    {
        lua_pushstring(state, Luau::LintWarning::getName(static_cast<Luau::LintWarning::Code>(i)));
        lua_rawseti(state, -2, i);
    }
    return 1;
}
