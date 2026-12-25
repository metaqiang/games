#ifndef WSF_UNIT_STUBS
#define WSF_UNIT_STUBS
#include <stddef.h>
#include <stdint.h>
typedef wchar_t WCHAR;
typedef uint32_t DWORD;
typedef int BOOL;
typedef void *HANDLE;
typedef struct { DWORD cb; uint8_t padding[100]; } STARTUPINFOW;
typedef struct { HANDLE hProcess,hThread; DWORD dwProcessId, dwThreadId; } PROCESS_INFORMATION;
#define FALSE 0
#define TRUE 1
#define WINAPI
#define INVALID_FILE_ATTRIBUTES 0xffffffffu
#define FILE_ATTRIBUTE_DIRECTORY 0x10u
#define MB_ICONERROR 0x10
#define MB_OK 0
#define WAIT_OBJECT_0 0u
#define INFINITE 0xffffffffu
int MessageBoxW(void *,const WCHAR *,const WCHAR *,unsigned);
_Noreturn void ExitProcess(DWORD);
DWORD GetFileAttributesW(const WCHAR *);
DWORD GetModuleFileNameW(void *,WCHAR *,DWORD);
WCHAR *GetCommandLineW(void);
BOOL CreateProcessW(const WCHAR *, WCHAR *, void *, void *, BOOL,DWORD,void *,const WCHAR *,STARTUPINFOW *,PROCESS_INFORMATION *);
BOOL CloseHandle(HANDLE);
DWORD WaitForSingleObject(HANDLE,DWORD);
BOOL GetExitCodeProcess(HANDLE,DWORD *);
#endif
