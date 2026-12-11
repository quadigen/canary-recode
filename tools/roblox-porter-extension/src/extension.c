#if !defined(_WIN32)
#  define _POSIX_C_SOURCE 200809L
#endif
#include "kinemium_plugin.h"
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#if defined(_WIN32)
#  include <process.h>
#  include <stdlib.h>
#  include <windows.h>
#  define PORTER_WINDOWS 1
#else
#  include <signal.h>
#  include <sys/types.h>
#  include <sys/wait.h>
#  include <unistd.h>
#  define PORTER_WINDOWS 0
#endif
#define PORTER_PATH_CAPACITY 2048
static Kinemium_Context *plugin_context;
static intptr_t porter_process = -1;
static bool porter_running;

static bool copy_string_argument(const Kinemium_Value *value, char *output, size_t capacity) {
    if (!value || value->kind != KINEMIUM_VALUE_STRING || !value->text ||
        value->text_length == 0 || value->text_length >= capacity) return false;
    memcpy(output, value->text, (size_t)value->text_length);
    output[value->text_length] = '\0';
    return true;
}

static void log_luau_failure(Kinemium_Context *context, const char *fallback) {
    char error[512];
    if (context && Kinemium_CopyLastError(context, error, sizeof(error)) > 0) {
        (void)Kinemium_Log(context, KINEMIUM_LOG_ERROR, error);
    } else if (context) {
        (void)Kinemium_Log(context, KINEMIUM_LOG_ERROR, fallback);
    }
}

static bool launch_porter(const char *script, const char *input, const char *destination,
                          bool download_assets, bool embed_script_images) {
    char *arguments[10];
    int count = 0;
#if PORTER_WINDOWS
    arguments[count++] = "python";
#else
    arguments[count++] = "python3";
#endif
    arguments[count++] = (char *)script;
    arguments[count++] = (char *)input;
    arguments[count++] = "--output";
    arguments[count++] = (char *)destination;
    arguments[count++] = "--summary";
    if (!download_assets) arguments[count++] = "--no-download-assets";
    if (embed_script_images) arguments[count++] = "--embed-script-images";
    arguments[count] = NULL;
#if PORTER_WINDOWS
    intptr_t process = _spawnvp(_P_NOWAIT, arguments[0], (const char * const *)arguments);
    if (process == -1) return false;
    porter_process = process;
#else
    pid_t process = fork();
    if (process < 0) return false;
    if (process == 0) {
        execvp(arguments[0], arguments);
        _exit(127);
    }
    porter_process = (intptr_t)process;
#endif
    porter_running = true;
    return true;
}

static bool porter_start_callback(void *user_data, uint32_t argument_count,
                                  const Kinemium_Value *arguments, Kinemium_Value *output) {
    (void)user_data;
    if (!plugin_context || !output || !arguments || argument_count < 5 || porter_running) return false;
    char input[PORTER_PATH_CAPACITY], destination[PORTER_PATH_CAPACITY], script[PORTER_PATH_CAPACITY];
    if (!copy_string_argument(&arguments[0], input, sizeof(input)) ||
        !copy_string_argument(&arguments[1], destination, sizeof(destination)) ||
        !copy_string_argument(&arguments[2], script, sizeof(script))) {
        (void)Kinemium_SetGlobalString(plugin_context, "RobloxPorterStatus",
                                      "Enter valid input, output, and porter.py paths.");
        return false;
    }
    bool download_assets = arguments[3].kind == KINEMIUM_VALUE_BOOLEAN && arguments[3].boolean;
    bool embed_script_images = arguments[4].kind == KINEMIUM_VALUE_BOOLEAN && arguments[4].boolean;
    if (!launch_porter(script, input, destination, download_assets, embed_script_images)) {
        (void)Kinemium_SetGlobalString(plugin_context, "RobloxPorterStatus",
                                      "Could not start Python. Install Python and check PATH.");
        return false;
    }
    memset(output, 0, sizeof(*output));
    output->kind = KINEMIUM_VALUE_BOOLEAN;
    output->boolean = true;
    (void)Kinemium_SetGlobalString(plugin_context, "RobloxPorterStatus",
                                  "Conversion started. Kinemium remains responsive.");
    return true;
}

static void update_process_status(void) {
    if (!plugin_context || !porter_running || porter_process < 0) return;
    int status = 0;
#if PORTER_WINDOWS
    intptr_t result = _cwait(&status, (intptr_t)porter_process, _WAIT_NOHANG);
    if (result == 0) return;
    if (result == -1) {
        porter_running = false; porter_process = -1;
        (void)Kinemium_SetGlobalString(plugin_context, "RobloxPorterStatus", "Could not read Python process status.");
        return;
    }
    bool succeeded = status == 0;
#else
    pid_t result = waitpid((pid_t)porter_process, &status, WNOHANG);
    if (result == 0) return;
    if (result < 0) {
        porter_running = false; porter_process = -1;
        (void)Kinemium_SetGlobalString(plugin_context, "RobloxPorterStatus", "Could not read Python process status.");
        return;
    }
    bool succeeded = WIFEXITED(status) && WEXITSTATUS(status) == 0;
#endif
    porter_running = false; porter_process = -1;
    (void)Kinemium_SetGlobalString(plugin_context, "RobloxPorterStatus",
        succeeded ? "Import completed. Check the output path for the .kine project."
                  : "Import failed. Check the porter path, input file, and Python dependencies.");
}

static const char *porter_ui =
"local host = game:GetService('CoreGui')\n"
"local old = host:FindFirstChild('KinemiumRobloxPorter') if old then old:Destroy() end\n"
"local screen = Instance.new('ScreenGui') screen.Name = 'KinemiumRobloxPorter' screen.ResetOnSpawn = false screen.DisplayOrder = 100 screen.Parent = host\n"
"local panel = Instance.new('Frame') panel.Name = 'Panel' panel.AnchorPoint = Vector2.new(0.5,0.5) panel.Position = UDim2.fromScale(0.5,0.5) panel.Size = UDim2.fromOffset(520,420) panel.BackgroundColor3 = Color3.fromRGB(24,28,38) panel.BorderSizePixel = 0 panel.Parent = screen\n"
"local corner = Instance.new('UICorner',panel) corner.CornerRadius = UDim.new(0,12)\n"
"local title = Instance.new('TextLabel',panel) title.Position = UDim2.fromOffset(24,18) title.Size = UDim2.new(1,-48,0,30) title.BackgroundTransparency = 1 title.Text = 'ROBLOX GAME PORTER' title.Font = Enum.Font.GothamBold title.TextSize = 19 title.TextColor3 = Color3.fromRGB(240,244,250) title.TextXAlignment = Enum.TextXAlignment.Left\n"
"local subtitle = Instance.new('TextLabel',panel) subtitle.Position = UDim2.fromOffset(24,49) subtitle.Size = UDim2.new(1,-48,0,22) subtitle.BackgroundTransparency = 1 subtitle.Text = 'Convert .rbxl / .rbxm files into Kinemium projects' subtitle.Font = Enum.Font.Gotham subtitle.TextSize = 12 subtitle.TextColor3 = Color3.fromRGB(160,171,190)\n"
"local function field(caption,y,initial,hint) local l=Instance.new('TextLabel',panel) l.Position=UDim2.fromOffset(24,y) l.Size=UDim2.new(1,-48,0,18) l.BackgroundTransparency=1 l.Text=caption l.Font=Enum.Font.GothamMedium l.TextSize=12 l.TextColor3=Color3.fromRGB(196,205,220) l.TextXAlignment=Enum.TextXAlignment.Left local b=Instance.new('TextBox',panel) b.Position=UDim2.fromOffset(24,y+22) b.Size=UDim2.new(1,-48,0,36) b.BackgroundColor3=Color3.fromRGB(36,42,55) b.BorderSizePixel=0 b.Text=initial b.PlaceholderText=hint b.ClearTextOnFocus=false b.Font=Enum.Font.Code b.TextSize=12 b.TextColor3=Color3.fromRGB(235,240,248) b.PlaceholderColor3=Color3.fromRGB(115,127,146) b.TextXAlignment=Enum.TextXAlignment.Left local c=Instance.new('UICorner',b) c.CornerRadius=UDim.new(0,6) return b end\n"
"local input=field('ROBLOX FILE',82,'','Absolute path to a .rbxl or .rbxm file')\n"
"local destination=field('OUTPUT PROJECT',151,'','Absolute path for the output .kine file')\n"
"local porter=field('PORTER SCRIPT',220,'tools/porter.py','Path to Kinemium tools/porter.py')\n"
"local downloadAssets=false local embedImages=false\n"
"local function toggle(caption,y,isDownload) local b=Instance.new('TextButton',panel) b.Position=UDim2.fromOffset(24,y) b.Size=UDim2.new(1,-48,0,25) b.BackgroundTransparency=1 b.TextXAlignment=Enum.TextXAlignment.Left b.Font=Enum.Font.Gotham b.TextSize=12 b.TextColor3=Color3.fromRGB(192,202,218) local function refresh() local v= isDownload and downloadAssets or embedImages b.Text=(v and '☑  ' or '□  ')..caption end b.Activated:Connect(function() if isDownload then downloadAssets=not downloadAssets else embedImages=not embedImages end refresh() end) refresh() end\n"
"toggle('Download Roblox assets',290,true) toggle('Embed script image / sound assets',316,false)\n"
"local status=Instance.new('TextLabel',panel) status.Position=UDim2.fromOffset(24,348) status.Size=UDim2.new(1,-48,0,22) status.BackgroundTransparency=1 status.Text='Ready. Asset downloads may require Roblox credentials.' status.Font=Enum.Font.Gotham status.TextSize=11 status.TextColor3=Color3.fromRGB(151,167,188) status.TextXAlignment=Enum.TextXAlignment.Left\n"
"local run=Instance.new('TextButton',panel) run.Position=UDim2.fromOffset(24,378) run.Size=UDim2.new(1,-48,0,30) run.BackgroundColor3=Color3.fromRGB(75,151,115) run.BorderSizePixel=0 run.Text='CONVERT TO KINEMIUM' run.Font=Enum.Font.GothamBold run.TextSize=12 run.TextColor3=Color3.fromRGB(255,255,255) local rc=Instance.new('UICorner',run) rc.CornerRadius=UDim.new(0,6)\n"
"run.Activated:Connect(function() local ok=robloxPorterStart(input.Text,destination.Text,porter.Text,downloadAssets,embedImages) if not ok then status.Text=tostring(RobloxPorterStatus or 'Could not start conversion.') end end)\n"
"task.spawn(function() while screen.Parent do task.wait(0.5) status.Text=tostring(RobloxPorterStatus or status.Text) end end)\n";

static bool plugin_start(Kinemium_Context *context) {
    if (!context || Kinemium_GetABIMajor() != KINEMIUM_ABI_MAJOR) return false;
    plugin_context = context; porter_process = -1; porter_running = false;
    if (!Kinemium_RegisterNativeFunction(context, "robloxPorterStart", porter_start_callback, NULL)) {
        (void)Kinemium_Log(context, KINEMIUM_LOG_ERROR,
                           "Roblox Porter could not register robloxPorterStart.");
        plugin_context = NULL; return false;
    }
    if (!Kinemium_RunLuau(context, porter_ui)) {
        log_luau_failure(context, "Roblox Porter UI script failed to run.");
        (void)Kinemium_RunLuau(plugin_context,
            "local host = game:GetService('CoreGui') "
            "local gui = host:FindFirstChild('KinemiumRobloxPorter') "
            "if gui then gui:Destroy() end");
        (void)Kinemium_UnregisterNativeFunction(context, "robloxPorterStart");
        plugin_context = NULL; return false;
    }
    (void)Kinemium_SetGlobalString(context, "RobloxPorterStatus", "Ready to import a Roblox place.");
    (void)Kinemium_Log(context, KINEMIUM_LOG_INFO, "Roblox Porter extension loaded");
    return true;
}
static void plugin_update(double delta_seconds) { (void)delta_seconds; update_process_status(); }
static void plugin_stop(void) {
    if (!plugin_context) return;
    (void)Kinemium_RunLuau(plugin_context, "local host=game:GetService('CoreGui') local gui=host:FindFirstChild('KinemiumRobloxPorter') if gui then gui:Destroy() end");
    (void)Kinemium_UnregisterNativeFunction(plugin_context, "robloxPorterStart");
    if (porter_running && porter_process >= 0) {
#if PORTER_WINDOWS
        HANDLE process = OpenProcess(PROCESS_TERMINATE | SYNCHRONIZE, FALSE, (DWORD)porter_process);
        if (process) {
            (void)TerminateProcess(process, 1);
            (void)WaitForSingleObject(process, 2000);
            CloseHandle(process);
        }
        int status = 0;
        (void)_cwait(&status, (intptr_t)porter_process, _WAIT_CHILD);
#else
        (void)kill((pid_t)porter_process, SIGTERM);
        (void)waitpid((pid_t)porter_process, NULL, 0);
#endif
    }
    porter_process = -1;
    porter_running = false;
    plugin_context = NULL;
}
KINEMIUM_PLUGIN_EXPORT const Kinemium_PluginDesc *KINEMIUM_PLUGIN_CALL Kinemium_PluginEntry(void) {
    static const Kinemium_PluginDesc descriptor = {
        sizeof(Kinemium_PluginDesc), KINEMIUM_PLUGIN_ABI_MAJOR, KINEMIUM_PLUGIN_ABI_MINOR,
        "KinemiumRobloxPorter", plugin_start, plugin_update, plugin_stop
    };
    return &descriptor;
}
