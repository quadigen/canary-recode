#include "kinemium_language.h"
#include "kinemium_plugin.h"

#include <ctype.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define TINY_MAX_ARGUMENTS 8
#define TINY_MAX_STEPS 1000000

typedef struct Variable {
    char *name;
    Kinemium_Variant value;
    struct Variable *next;
} Variable;

typedef struct Script {
    uint64_t id;
    Kinemium_Handle instance;
    char *name;
    char *text;
    char **lines;
    int line_count;
    Variable *variables;
    int users;
    bool stopped;
    struct Script *next;
} Script;

typedef struct Task {
    Script *script;
    int line;
    uint64_t call;
    bool module;
    double wait_until;
    bool waiting_for_call;
    char *result_name;
    bool failed;
    char error[512];
    Variable *locals;
    struct Task *next;
} Task;

typedef struct Function {
    uint64_t script;
    int line;
} Function;

typedef struct Parser {
    const char *at;
    Task *task;
    bool check_only;
    bool failed;
    char error[512];
} Parser;

static Kinemium_Context *engine;
static Script *scripts;
static Task *tasks;
static double now;

static char *copy_text(const char *text, size_t length) {
    char *copy = malloc(length + 1);
    memcpy(copy, text, length);
    copy[length] = 0;
    return copy;
}

static Kinemium_Variant text_value(const char *text) {
    Kinemium_Variant value = {0};
    value.kind = KINEMIUM_VARIANT_STRING;
    value.text = text;
    value.text_length = strlen(text);
    return value;
}

static Kinemium_Variant number_value(double number) {
    Kinemium_Variant value = {0};
    value.kind = KINEMIUM_VARIANT_NUMBER;
    value.number = number;
    return value;
}

static void free_variables(Variable *variable) {
    while (variable) {
        Variable *next = variable->next;
        Kinemium_VariantRelease(engine, &variable->value);
        free(variable->name);
        free(variable);
        variable = next;
    }
}

static Variable *find_variable(Variable *variable, const char *name) {
    while (variable && strcmp(variable->name, name) != 0) variable = variable->next;
    return variable;
}

static void set_variable(Variable **list, const char *name, Kinemium_Variant value) {
    Variable *variable = find_variable(*list, name);
    if (variable) {
        Kinemium_VariantRelease(engine, &variable->value);
    } else {
        variable = calloc(1, sizeof(*variable));
        variable->name = copy_text(name, strlen(name));
        variable->next = *list;
        *list = variable;
    }
    variable->value = value;
}

static Script *find_script(uint64_t id) {
    Script *script = scripts;
    while (script && script->id != id) script = script->next;
    return script;
}

static void drop_script(Script *script) {
    if (--script->users > 0) return;
    free_variables(script->variables);
    free(script->lines);
    free(script->text);
    free(script->name);
    free(script);
}

static void drop_task(Task *task) {
    Task **link = &tasks;
    while (*link && *link != task) link = &(*link)->next;
    if (*link) *link = task->next;
    free_variables(task->locals);
    free(task->result_name);
    drop_script(task->script);
    free(task);
}

static void parser_fail(Parser *parser, const char *format, ...) {
    va_list arguments;
    if (parser->failed) return;
    parser->failed = true;
    va_start(arguments, format);
    vsnprintf(parser->error, sizeof(parser->error), format, arguments);
    va_end(arguments);
}

static void parser_engine_error(Parser *parser) {
    char message[400] = "the call failed";
    Kinemium_CopyLastError(engine, message, sizeof(message));
    parser_fail(parser, "%s", message);
}

static void skip_spaces(Parser *parser) {
    while (*parser->at == ' ' || *parser->at == '\t') parser->at++;
}

static bool take(Parser *parser, char character) {
    skip_spaces(parser);
    if (*parser->at != character) return false;
    parser->at++;
    return true;
}

static bool take_name(Parser *parser, char *name, size_t capacity) {
    size_t length = 0;
    skip_spaces(parser);
    if (!isalpha((unsigned char)*parser->at) && *parser->at != '_') return false;
    while (isalnum((unsigned char)*parser->at) || *parser->at == '_') {
        if (length + 1 < capacity) name[length++] = *parser->at;
        parser->at++;
    }
    name[length] = 0;
    return true;
}

static bool take_word(Parser *parser, const char *word) {
    size_t length = strlen(word);
    skip_spaces(parser);
    if (strncmp(parser->at, word, length) != 0) return false;
    if (isalnum((unsigned char)parser->at[length]) || parser->at[length] == '_') return false;
    parser->at += length;
    return true;
}

static bool at_end(Parser *parser) {
    skip_spaces(parser);
    return *parser->at == 0 || *parser->at == '#';
}

static Kinemium_Variant parse_expression(Parser *parser);

static int parse_arguments(Parser *parser, Kinemium_Variant *arguments) {
    int count = 0;
    if (take(parser, ')')) return 0;
    do {
        if (count == TINY_MAX_ARGUMENTS) {
            parser_fail(parser, "a call can have at most %d arguments", TINY_MAX_ARGUMENTS);
            break;
        }
        arguments[count++] = parse_expression(parser);
    } while (!parser->failed && take(parser, ','));
    if (!parser->failed && !take(parser, ')')) parser_fail(parser, "expected )");
    return count;
}

static void function_called(
    Kinemium_Context *context, void *user_data, uint64_t call,
    const Kinemium_Variant *arguments, uint32_t argument_count);

static void function_released(void *user_data) {
    free(user_data);
}

static Kinemium_Variant look_up(Parser *parser, const char *name) {
    Kinemium_Variant value = {0};
    Script *script;
    Variable *variable;
    if (parser->check_only) return value;
    script = parser->task->script;
    variable = find_variable(parser->task->locals, name);
    if (!variable) variable = find_variable(script->variables, name);
    if (variable) {
        if (!Kinemium_VariantCopy(engine, &variable->value, &value)) parser_engine_error(parser);
    } else if (strcmp(name, "script") == 0) {
        value.kind = KINEMIUM_VARIANT_INSTANCE;
        value.instance = script->instance;
    } else if (!Kinemium_VariantGetGlobal(engine, name, &value)) {
        parser_engine_error(parser);
    }
    return value;
}

static Kinemium_Variant parse_value(Parser *parser) {
    Kinemium_Variant value = {0};
    char name[128];
    skip_spaces(parser);
    if (*parser->at == '"') {
        const char *start = ++parser->at;
        while (*parser->at && *parser->at != '"') parser->at++;
        if (!*parser->at) {
            parser_fail(parser, "this text has no closing quote");
            return value;
        }
        if (!parser->check_only) {
            Kinemium_Variant borrowed = {0};
            borrowed.kind = KINEMIUM_VARIANT_STRING;
            borrowed.text = start;
            borrowed.text_length = (uint64_t)(parser->at - start);
            if (!Kinemium_VariantCopy(engine, &borrowed, &value)) parser_engine_error(parser);
        }
        parser->at++;
    } else if (isdigit((unsigned char)*parser->at) || *parser->at == '-') {
        char *end;
        value = number_value(strtod(parser->at, &end));
        if (end == parser->at) parser_fail(parser, "expected a number");
        parser->at = end;
    } else if (take_word(parser, "true") || take_word(parser, "false")) {
        value.kind = KINEMIUM_VARIANT_BOOLEAN;
        value.boolean = parser->at[-2] == 'u';
    } else if (take_word(parser, "nil")) {
        return value;
    } else if (take_word(parser, "require")) {
        Kinemium_Variant arguments[TINY_MAX_ARGUMENTS] = {{0}};
        int count = take(parser, '(') ? parse_arguments(parser, arguments) : 0;
        if (!parser->failed && count != 1) parser_fail(parser, "require needs one module");
        if (!parser->failed && !parser->check_only) {
            Kinemium_Variant require = {0};
            Kinemium_Variant module = arguments[0];
            uint32_t returned;
            if (module.kind == KINEMIUM_VARIANT_STRING) {
                Kinemium_Handle found = Kinemium_ResolveModule(
                    engine, parser->task->script->instance, module.text);
                if (found) {
                    memset(&module, 0, sizeof(module));
                    module.kind = KINEMIUM_VARIANT_INSTANCE;
                    module.instance = found;
                }
            }
            if (!Kinemium_VariantGetGlobal(engine, "require", &require) ||
                !Kinemium_VariantCall(engine, &require, &module, 1, &value, 1, &returned)) {
                parser_engine_error(parser);
            }
            Kinemium_VariantRelease(engine, &require);
        }
        for (int index = 0; index < count; index++) Kinemium_VariantRelease(engine, &arguments[index]);
    } else if (take_name(parser, name, sizeof(name))) {
        value = look_up(parser, name);
    } else {
        parser_fail(parser, "expected a value");
    }

    while (!parser->failed) {
        Kinemium_Variant result = {0};
        if (*parser->at == '.') {
            Kinemium_Variant key;
            parser->at++;
            if (!take_name(parser, name, sizeof(name))) {
                parser_fail(parser, "expected a name after .");
                break;
            }
            key = text_value(name);
            if (!parser->check_only && !Kinemium_VariantGet(engine, &value, &key, &result)) {
                parser_engine_error(parser);
            }
        } else if (*parser->at == ':' || *parser->at == '(') {
            Kinemium_Variant arguments[TINY_MAX_ARGUMENTS] = {{0}};
            bool method = *parser->at == ':';
            uint32_t returned = 0;
            int count;
            bool ok = true;
            parser->at++;
            if (method && (!take_name(parser, name, sizeof(name)) || !take(parser, '('))) {
                parser_fail(parser, "expected a method call after :");
                break;
            }
            count = parse_arguments(parser, arguments);
            if (!parser->failed && !parser->check_only) {
                ok = method
                    ? Kinemium_VariantCallMethod(engine, &value, name, arguments, (uint32_t)count, &result, 1, &returned)
                    : Kinemium_VariantCall(engine, &value, arguments, (uint32_t)count, &result, 1, &returned);
                if (!ok) parser_engine_error(parser);
            }
            for (int index = 0; index < count; index++) Kinemium_VariantRelease(engine, &arguments[index]);
        } else {
            break;
        }
        Kinemium_VariantRelease(engine, &value);
        value = result;
    }
    return value;
}

static Kinemium_Variant parse_expression(Parser *parser) {
    Kinemium_Variant left = parse_value(parser);
    while (!parser->failed && !at_end(parser) && strchr("+-*/", *parser->at)) {
        char operation = *parser->at++;
        Kinemium_Variant right = parse_value(parser);
        if (!parser->failed && !parser->check_only) {
            if (left.kind != KINEMIUM_VARIANT_NUMBER || right.kind != KINEMIUM_VARIANT_NUMBER) {
                parser_fail(parser, "%c needs two numbers", operation);
            } else if (operation == '+') {
                left.number += right.number;
            } else if (operation == '-') {
                left.number -= right.number;
            } else if (operation == '*') {
                left.number *= right.number;
            } else {
                left.number /= right.number;
            }
        }
        Kinemium_VariantRelease(engine, &right);
    }
    return left;
}

static int find_function_end(Script *script, int line) {
    for (int index = line + 1; index < script->line_count; index++) {
        Parser parser = {.at = script->lines[index]};
        if (take_word(&parser, "end")) return index;
    }
    return -1;
}

static void call_completed(
    Kinemium_Context *context, void *user_data, int32_t status,
    const Kinemium_Variant *results, uint32_t result_count) {
    Task *task = user_data;
    (void)context;
    task->waiting_for_call = false;
    if (status == KINEMIUM_COMPLETION_CANCELLED || task->script->stopped) return;
    if (status == KINEMIUM_COMPLETION_FAILED) {
        task->failed = true;
        snprintf(task->error, sizeof(task->error), "%.*s",
                 (int)results[0].text_length, results[0].text ? results[0].text : "");
    } else if (task->result_name) {
        Kinemium_Variant value = {0};
        if (result_count > 0) Kinemium_VariantCopy(engine, &results[0], &value);
        set_variable(task->locals ? &task->locals : &task->script->variables, task->result_name, value);
    }
}

static bool run_line(Parser *parser, bool *finished) {
    Task *task = parser->task;
    char name[128];
    if (at_end(parser)) return false;

    if (take_word(parser, "func")) {
        Function *function;
        Kinemium_Variant value = {0};
        if (!take_name(parser, name, sizeof(name))) parser_fail(parser, "expected a function name");
        if (parser->check_only) {
            char argument[128];
            while (take_name(parser, argument, sizeof(argument))) {}
        } else {
            function = malloc(sizeof(*function));
            function->script = task->script->id;
            function->line = task->line - 1;
            if (Kinemium_VariantNewFunction(engine, function_called, function, function_released, &value)) {
                set_variable(&task->script->variables, name, value);
            } else {
                free(function);
                parser_engine_error(parser);
            }
            task->line = find_function_end(task->script, task->line - 1) + 1;
            return false;
        }
    } else if (take_word(parser, "end")) {
        *finished = true;
    } else if (take_word(parser, "return")) {
        Kinemium_Variant value = {0};
        if (!at_end(parser)) value = parse_expression(parser);
        if (!parser->failed && !parser->check_only && task->call) {
            if (!Kinemium_VariantCallReturn(engine, task->call, &value, 1)) parser_engine_error(parser);
            task->call = 0;
        }
        Kinemium_VariantRelease(engine, &value);
        *finished = true;
    } else if (take_word(parser, "wait")) {
        Kinemium_Variant seconds = at_end(parser) ? number_value(0) : parse_expression(parser);
        if (!parser->failed && !parser->check_only) {
            if (seconds.kind != KINEMIUM_VARIANT_NUMBER) parser_fail(parser, "wait needs a number");
            task->wait_until = now + (seconds.number > 1e-6 ? seconds.number : 1e-6);
        }
        Kinemium_VariantRelease(engine, &seconds);
        return !parser->failed;
    } else if (take_word(parser, "await")) {
        Kinemium_Variant function;
        Kinemium_Variant arguments[TINY_MAX_ARGUMENTS] = {{0}};
        int count;
        free(task ? task->result_name : NULL);
        if (task) task->result_name = NULL;
        if (!take_name(parser, name, sizeof(name)) || !take(parser, '=')) {
            parser_fail(parser, "write await result = function, arguments");
            return false;
        }
        function = parse_value(parser);
        for (count = 0; !parser->failed && count < TINY_MAX_ARGUMENTS && take(parser, ',');) {
            arguments[count++] = parse_expression(parser);
        }
        if (!parser->failed && !parser->check_only) {
            task->result_name = copy_text(name, strlen(name));
            task->waiting_for_call = true;
            if (!Kinemium_VariantCallAsync(engine, &function, arguments, (uint32_t)count, call_completed, task)) {
                task->waiting_for_call = false;
                parser_engine_error(parser);
            }
        }
        Kinemium_VariantRelease(engine, &function);
        for (int index = 0; index < count; index++) Kinemium_VariantRelease(engine, &arguments[index]);
        return !parser->failed;
    } else if (take_word(parser, "let")) {
        Kinemium_Variant value;
        if (!take_name(parser, name, sizeof(name)) || !take(parser, '=')) {
            parser_fail(parser, "write let name = value");
            return false;
        }
        value = parse_expression(parser);
        if (parser->failed || parser->check_only) {
            Kinemium_VariantRelease(engine, &value);
        } else {
            set_variable(task->locals ? &task->locals : &task->script->variables, name, value);
        }
    } else if (take_word(parser, "set")) {
        const char *start;
        const char *dot = NULL;
        const char *scan;
        skip_spaces(parser);
        start = parser->at;
        for (scan = start; *scan && *scan != '='; scan++) {
            if (*scan == '.') dot = scan;
        }
        if (*scan != '=' || !dot) {
            parser_fail(parser, "write set object.Property = value");
            return false;
        }
        {
            char *path = copy_text(start, (size_t)(dot - start));
            Parser target_parser = {.at = path, .task = task, .check_only = parser->check_only};
            Kinemium_Variant target = parse_value(&target_parser);
            Kinemium_Variant value = {0};
            if (target_parser.failed) parser_fail(parser, "%s", target_parser.error);
            parser->at = dot + 1;
            if (!take_name(parser, name, sizeof(name)) || !take(parser, '=')) {
                parser_fail(parser, "write set object.Property = value");
            } else {
                Kinemium_Variant key = text_value(name);
                value = parse_expression(parser);
                if (!parser->failed && !parser->check_only &&
                    !Kinemium_VariantSet(engine, &target, &key, &value)) {
                    parser_engine_error(parser);
                }
            }
            Kinemium_VariantRelease(engine, &target);
            Kinemium_VariantRelease(engine, &value);
            free(path);
        }
    } else {
        Kinemium_Variant value = parse_expression(parser);
        Kinemium_VariantRelease(engine, &value);
    }
    if (!parser->failed && !at_end(parser)) parser_fail(parser, "unexpected %s", parser->at);
    return false;
}

static void finish_task(Task *task) {
    if (task->call && !task->script->stopped) {
        Kinemium_Variant nothing = {0};
        Kinemium_VariantCallReturn(engine, task->call, &nothing, 1);
    }
    drop_task(task);
}

static void run_task(Task *task) {
    Script *script = task->script;
    uint64_t previous = Kinemium_SetCurrentScript(engine, script->id);
    for (int steps = 0; !script->stopped; steps++) {
        Parser parser = {.task = task};
        bool finished = false;
        bool waiting = false;
        if (task->failed) {
            parser_fail(&parser, "%s", task->error);
        } else if (steps == TINY_MAX_STEPS) {
            parser_fail(&parser, "this script ran too long without waiting");
        } else if (task->line >= script->line_count) {
            break;
        } else {
            parser.at = script->lines[task->line++];
            waiting = run_line(&parser, &finished);
        }
        if (parser.failed) {
            if (task->call) {
                char message[700];
                snprintf(message, sizeof(message), "%s:%d: %s", script->name, task->line, parser.error);
                Kinemium_VariantCallFail(engine, task->call, message);
                task->call = 0;
            } else {
                Kinemium_ReportScriptError(engine, script->instance, parser.error, (uint32_t)task->line, 0);
            }
            break;
        }
        if (finished) break;
        if (waiting && (task->waiting_for_call || task->wait_until > 0)) {
            Kinemium_SetCurrentScript(engine, previous);
            return;
        }
    }
    if (!task->waiting_for_call) finish_task(task);
    Kinemium_SetCurrentScript(engine, previous);
}

static Task *new_task(Script *script, int line, uint64_t call) {
    Task *task = calloc(1, sizeof(*task));
    task->script = script;
    task->line = line;
    task->call = call;
    task->next = tasks;
    tasks = task;
    script->users++;
    return task;
}

static void function_called(
    Kinemium_Context *context, void *user_data, uint64_t call,
    const Kinemium_Variant *arguments, uint32_t argument_count) {
    Function *function = user_data;
    Script *script = find_script(function->script);
    Parser parser = {.at = script->lines[function->line]};
    Task *task = new_task(script, function->line + 1, call);
    char name[128];
    (void)context;
    take_word(&parser, "func");
    take_name(&parser, name, sizeof(name));
    set_variable(&task->locals, "", number_value(argument_count));
    for (uint32_t index = 0; take_name(&parser, name, sizeof(name)); index++) {
        Kinemium_Variant value = {0};
        if (index < argument_count) Kinemium_VariantCopy(engine, &arguments[index], &value);
        set_variable(&task->locals, name, value);
    }
    run_task(task);
}

static Script *new_script(const Kinemium_ScriptInfo *info) {
    Script *script = calloc(1, sizeof(*script));
    char *at;
    script->id = info->script;
    script->instance = info->instance;
    script->name = copy_text(info->name, strlen(info->name));
    script->text = copy_text(info->source, (size_t)info->source_length);
    script->users = 1;
    script->line_count = 1;
    for (at = script->text; *at; at++) script->line_count += *at == '\n';
    script->lines = malloc(sizeof(char *) * (size_t)script->line_count);
    at = script->text;
    for (int index = 0; index < script->line_count; index++) {
        script->lines[index] = at;
        at += strcspn(at, "\n");
        if (at > script->lines[index] && at[-1] == '\r') at[-1] = 0;
        if (*at) *at++ = 0;
    }
    return script;
}

static bool language_compile(
    Kinemium_Context *context, void *user_data, const Kinemium_ScriptInfo *info) {
    Script *script = new_script(info);
    bool ok = true;
    (void)user_data;
    for (int line = 0; line < script->line_count; line++) {
        Parser parser = {.at = script->lines[line], .check_only = true};
        Parser start = {.at = script->lines[line]};
        bool finished;
        run_line(&parser, &finished);
        if (!parser.failed && take_word(&start, "func") && find_function_end(script, line) < 0) {
            parser_fail(&parser, "this func has no end");
        }
        if (parser.failed) {
            Kinemium_ReportScriptError(
                context, info->instance, parser.error, (uint32_t)line + 1,
                (uint32_t)(parser.at - script->lines[line]) + 1);
            ok = false;
        }
    }
    drop_script(script);
    return ok;
}

static bool language_start(
    Kinemium_Context *context, void *user_data, const Kinemium_ScriptInfo *info) {
    Script *script = new_script(info);
    (void)context;
    (void)user_data;
    script->next = scripts;
    scripts = script;
    run_task(new_task(script, 0, 0));
    return true;
}

static void language_load_module(
    Kinemium_Context *context, void *user_data, const Kinemium_ScriptInfo *info, uint64_t call) {
    Script *script = new_script(info);
    (void)context;
    (void)user_data;
    script->next = scripts;
    scripts = script;
    run_task(new_task(script, 0, call));
}

static void language_stop(Kinemium_Context *context, void *user_data, uint64_t id) {
    Script **link = &scripts;
    Script *script;
    (void)context;
    (void)user_data;
    while (*link && (*link)->id != id) link = &(*link)->next;
    script = *link;
    if (!script) return;
    *link = script->next;
    script->stopped = true;
    drop_script(script);
}

static void language_step(
    Kinemium_Context *context, void *user_data, uint32_t stage, double delta_seconds) {
    (void)context;
    (void)user_data;
    if (stage != KINEMIUM_STAGE_HEARTBEAT) return;
    now += delta_seconds;
    for (bool again = true; again;) {
        again = false;
        for (Task *task = tasks; task; task = task->next) {
            if (task->waiting_for_call) continue;
            if (task->script->stopped) {
                drop_task(task);
            } else if (task->wait_until > now) {
                continue;
            } else {
                task->wait_until = 0;
                run_task(task);
            }
            again = true;
            break;
        }
    }
}

static bool highlight(
    void *user_data, const char *line, uint32_t length, uint64_t *state,
    Kinemium_Token *tokens, uint32_t capacity, uint32_t *count) {
    static const char *const words[] = {"func", "end", "let", "return", "wait"};
    uint32_t at = 0, used = 0;
    (void)user_data;
    (void)state;
    while (at < length && used < capacity) {
        uint32_t start = at, kind = KINEMIUM_TOKEN_PLAIN;
        unsigned char first = (unsigned char)line[at++];
        if (first == '#') {
            kind = KINEMIUM_TOKEN_COMMENT;
            at = length;
        } else if (first == '"') {
            kind = KINEMIUM_TOKEN_STRING;
            while (at < length && line[at] != '"') at++;
            if (at < length) at++;
        } else if (isdigit(first)) {
            kind = KINEMIUM_TOKEN_NUMBER;
            while (at < length && (isdigit((unsigned char)line[at]) || line[at] == '.')) at++;
        } else if (isalpha(first) || first == '_') {
            size_t index;
            kind = KINEMIUM_TOKEN_IDENTIFIER;
            while (at < length && (isalnum((unsigned char)line[at]) || line[at] == '_')) at++;
            for (index = 0; index < sizeof(words) / sizeof(*words); index++) {
                if (strlen(words[index]) == at - start && strncmp(words[index], line + start, at - start) == 0) {
                    kind = KINEMIUM_TOKEN_KEYWORD;
                }
            }
        } else if (strchr("()[]{}", first)) {
            kind = KINEMIUM_TOKEN_BRACKET;
        } else if (strchr("+-*/=<>", first)) {
            kind = KINEMIUM_TOKEN_OPERATOR;
        }
        tokens[used].start = start;
        tokens[used++].kind = kind;
    }
    *count = used;
    return true;
}

static bool plugin_start(Kinemium_Context *context) {
    Kinemium_LanguageDesc description = {0};
    engine = context;
    description.size = sizeof(description);
    description.abi_major = KINEMIUM_LANGUAGE_ABI_MAJOR;
    description.abi_minor = KINEMIUM_LANGUAGE_ABI_MINOR;
    description.name = "Tiny";
    description.start = language_start;
    description.stop = language_stop;
    description.load_module = language_load_module;
    description.compile = language_compile;
    description.step = language_step;
    if (!Kinemium_RegisterScriptLanguage(context, &description)) return false;
    return Kinemium_SetScriptTokenizer(context, "Tiny", highlight, NULL);
}

static void plugin_stop(void) {
    while (tasks) drop_task(tasks);
    engine = NULL;
}

KINEMIUM_PLUGIN_EXPORT const Kinemium_PluginDesc *
KINEMIUM_PLUGIN_CALL Kinemium_PluginEntry(void) {
    static const Kinemium_PluginDesc descriptor = {
        sizeof(Kinemium_PluginDesc),
        KINEMIUM_PLUGIN_ABI_MAJOR,
        KINEMIUM_PLUGIN_ABI_MINOR,
        "TinyLanguage",
        plugin_start,
        NULL,
        plugin_stop
    };
    return &descriptor;
}
