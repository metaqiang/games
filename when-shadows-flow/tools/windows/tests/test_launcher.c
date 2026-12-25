#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <setjmp.h>
#include "launcher.c"
_Static_assert(sizeof(WCHAR)==2,"Use 16-bit Windows code units");
static jmp_buf done;
static DWORD exit_code, engine_attr, pack_attr, create_result, wait_result, child_result, child_exit_code;
static unsigned checks, cases, messages, launches, event, desired_event, is_long;
static const char *case_label;
static const WCHAR *module_path, *input_line, *expected_engine, *expected_pack, *expected_dir, *expected_line, *message;
static WCHAR huge[CAPACITY+3];
#define CHECK(e) do { ++checks; if(!(e)) {fprintf(stderr,"FAIL %s: %d %s\n", case_label,__LINE__,#e);exit(2);} }while(0)
static int eq(const WCHAR *a,const WCHAR *b) {
    if (!a || !b) return a==b;
    while(*a && *a==*b){++a;++b;}
    return *a==*b;
}
static size_t length(const WCHAR *s) {size_t n=0;while(s[n])n++;return n;}
int MessageBoxW(void *h,const WCHAR *msg,const WCHAR *title,unsigned flags) {
    CHECK(!h && flags==(MB_ICONERROR | MB_OK)); CHECK(eq(title,L"When Shadows Flow"));
    ++messages; message=msg; return 0;
}
_Noreturn void ExitProcess(DWORD code) {exit_code=code; longjmp(done,1);}
DWORD GetFileAttributesW(const WCHAR *p) {
    if(eq(p,expected_engine))return engine_attr;
    CHECK(eq(p,expected_pack)); return pack_attr;
}
DWORD GetModuleFileNameW(void *unused,WCHAR *buf,DWORD n) {
    CHECK(!unused && n==CAPACITY); if(!module_path)return 0;
    size_t l=length(module_path); if(l>=n)return n;
    memcpy(buf,module_path,(l+1)*sizeof(WCHAR)); return (DWORD)l;
}
WCHAR *GetCommandLineW(void) {return (WCHAR *)input_line;}
static int process_handle,thread_handle;
BOOL CreateProcessW(const WCHAR *exe, WCHAR *line, void *pa, void *ta, BOOL inherit,DWORD flags,void *env,const WCHAR *cwd,STARTUPINFOW *si,PROCESS_INFORMATION *pi) {
    CHECK(eq(exe,expected_engine)); CHECK(eq(cwd,expected_dir));
    if(is_long)CHECK(length(line)==CAPACITY-1); else CHECK(eq(line,expected_line));
    CHECK(!pa && !ta && !inherit && !flags && !env && si->cb==sizeof(*si));
    ++launches;
    if(!create_result)return FALSE;
    pi->hProcess=&process_handle; pi->hThread=&thread_handle; return TRUE;
}
BOOL CloseHandle(HANDLE h) {
    if(h==&thread_handle)CHECK(event==0);
    else CHECK(h==&process_handle && event==(wait_result==WAIT_OBJECT_0?3u:2u));
    ++event;return TRUE;
}
DWORD WaitForSingleObject(HANDLE h,DWORD t) {
    CHECK(h==&process_handle && t==INFINITE && event==1);
    ++event;return wait_result;
}
BOOL GetExitCodeProcess(HANDLE h,DWORD *c) {
    CHECK(h==&process_handle && event==2); ++event;
    if(child_result)*c=child_exit_code;
    return child_result;
}
#define ROOT L"D:\\小猫 🐾\\Steam Library\\steamapps\\common\\When Shadows Flow\\"
#define LAUNCHER ROOT L"When Shadows Flow.exe"
#define DIR ROOT L"runtime"
#define EXE DIR L"\\engine.exe"
#define PKG DIR L"\\engine.pck"
#define Q L"\""
#define TAIL L"  -applaunch 123456\t--fullscreen --locale zh_CN -- +connect_lobby 9988123456789 --name \"白 猫\" --path \"C:\\游戏 目录\\save.json\" \"\" -extra=\\\"quoted\\\" "
#define MISSING L"Game files are missing. Extract the entire ZIP, including the runtime folder.\n请完整解压游戏压缩包，并保留 runtime 文件夹。"
#define LOCATE L"Could not locate the game directory."
#define OVERFLOW L"The installation path or command line is too long."
static void reset(const char *label) {
    case_label=label;
    engine_attr=pack_attr=0x20;create_result=child_result=1;child_exit_code=0;
    wait_result=WAIT_OBJECT_0; desired_event=4; event=messages=launches=is_long=0;
    module_path=LAUNCHER; expected_dir=DIR;expected_engine=EXE;expected_pack=PKG;
    input_line=Q LAUNCHER Q; expected_line=Q EXE Q;message=NULL;
    memset(directory,0,sizeof(directory));memset(engine,0,sizeof(engine));memset(pack,0,sizeof(pack));memset(command,0,sizeof(command));
    memset(&startup,0,sizeof(startup));memset(&child,0,sizeof(child));
}
static void run(DWORD code, unsigned calls, const WCHAR *error) {
    if(!setjmp(done)){start();CHECK(0);}
    CHECK(exit_code==code);CHECK(messages==(error!=NULL));CHECK(eq(message,error));CHECK(launches==calls);
    CHECK(event==((calls && create_result)?desired_event:0));
    puts(case_label); ++cases;
}
int main(void) {
    reset("Unicode directory, embedded spaces, emoji and no arguments"); run(0,1,NULL);
    reset("Steam arguments with mixed spacing and quotes"); input_line=Q LAUNCHER Q TAIL;expected_line=Q EXE Q TAIL; run(0,1,NULL);
    reset("Bare command name and tabs"); input_line=L"foo.exe\t  --windowed";expected_line=Q EXE Q L"\t  --windowed";run(0,1,NULL);
    reset("Different argv[0] never changes game path");input_line=L"\"C:\\Other Dir\\Alias.exe\" --version";expected_line=Q EXE Q L" --version";run(0,1,NULL);
    reset("Normal child exit code");child_exit_code=37;run(37,1,NULL);
    reset("32-bit child failure code");child_exit_code=0xc0000005u;run(0xc0000005u,1,NULL);
    reset("Missing engine");engine_attr=INVALID_FILE_ATTRIBUTES;run(1,0,MISSING);
    reset("Missing pack");pack_attr=INVALID_FILE_ATTRIBUTES;run(1,0,MISSING);
    reset("Directory in place of engine");engine_attr=FILE_ATTRIBUTE_DIRECTORY|0x2;run(1,0,MISSING);
    reset("Directory in place of pack");pack_attr=FILE_ATTRIBUTE_DIRECTORY;run(1,0,MISSING);
    reset("CreateProcess failure");create_result=0;run(1,1,L"Unable to start When Shadows Flow. Please verify the installed game files.");
    reset("Wait failure");wait_result=0xffffffffu;desired_event=3;run(1,1,NULL);
    reset("Exit-code query failure");child_result=0;run(1,1,NULL);
    reset("Unknown executable location");module_path=NULL;run(1,0,LOCATE);
    reset("No parent directory");module_path=L"game.exe";run(1,0,LOCATE);
    for(unsigned i=0;i<CAPACITY;i++)huge[i]=L'z';
    reset("Truncated executable location");module_path=huge;run(1,0,LOCATE);
    huge[CAPACITY-4]=L'\\';huge[CAPACITY-1]=0;
    reset("Runtime path exceeds maximum");module_path=huge;run(1,0,OVERFLOW);
    huge[0]=L'g';huge[1]=L' ';unsigned end=(unsigned)(CAPACITY-length(Q EXE Q));
    huge[end]=0;
    reset("Maximum legal command length");input_line=huge;is_long=1;run(0,1,NULL);
    huge[end]=L'x';huge[end+1]=0;
    reset("Command overflow");input_line=huge;run(1,0,OVERFLOW);
    printf("PASS: %u cases, %u checks\n",cases,checks);
}
