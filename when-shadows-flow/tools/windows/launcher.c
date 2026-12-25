// Small native Windows entry point. Resolve the adjacent runtime from this
// executable, not the caller's current directory or PATH. No shell or setup.
#define UNICODE
#define _UNICODE
#define WIN32_LEAN_AND_MEAN
#include <windows.h>

#define CAPACITY 32768
static WCHAR directory[CAPACITY], engine[CAPACITY], pack[CAPACITY], command[CAPACITY];
static STARTUPINFOW startup;
static PROCESS_INFORMATION child;

static void fail(const WCHAR *message) {
    MessageBoxW(NULL, message, L"When Shadows Flow", MB_ICONERROR | MB_OK);
    ExitProcess(1);
}

static void append(WCHAR *dst, DWORD *cursor, const WCHAR *text) {
    while (*text) {
        if (*cursor >= CAPACITY - 1)
            fail(L"The installation path or command line is too long.");
        dst[(*cursor)++] = *text++;
    }
    dst[*cursor] = 0;
}

static BOOL is_file(const WCHAR *path) {
    DWORD attributes = GetFileAttributesW(path);
    return attributes != INVALID_FILE_ATTRIBUTES && !(attributes & FILE_ATTRIBUTE_DIRECTORY);
}

void WINAPI start(void) {
    DWORD n = GetModuleFileNameW(NULL, directory, CAPACITY);
    if (n == 0 || n >= CAPACITY) fail(L"Could not locate the game directory.");
    while (n && directory[n - 1] != L'\\') --n;
    if (!n) fail(L"Could not locate the game directory.");
    append(directory, &n, L"runtime");
    DWORD j = 0;
    append(engine, &j, directory);
    append(engine, &j, L"\\engine.exe");
    j = 0;
    append(pack, &j, directory);
    append(pack, &j, L"\\engine.pck");
    if (!is_file(engine) || !is_file(pack))
        fail(L"Game files are missing. Extract the entire ZIP, including the runtime folder.\n"
             L"请完整解压游戏压缩包，并保留 runtime 文件夹。");

    // Replace argv[0] and pass the original tail through without re-quoting
    // paths or arguments supplied by Steam.
    const WCHAR *tail = GetCommandLineW();
    BOOL quoted = FALSE;
    while (*tail) {
        if (*tail == L'"') quoted = !quoted;
        if (!quoted && (*tail == L' ' || *tail == L'\t')) break;
        ++tail;
    }
    j = 0;
    append(command, &j, L"\"");
    append(command, &j, engine);
    append(command, &j, L"\"");
    append(command, &j, tail);

    startup.cb = sizeof(startup);
    if (!CreateProcessW(engine, command, NULL, NULL, FALSE, 0, NULL, directory, &startup, &child))
        fail(L"Unable to start When Shadows Flow. Please verify the installed game files.");
    CloseHandle(child.hThread);
    DWORD code = 1;
    if (WaitForSingleObject(child.hProcess, INFINITE) == WAIT_OBJECT_0)
        GetExitCodeProcess(child.hProcess, &code);
    CloseHandle(child.hProcess);
    ExitProcess(code);
}
