// Standalone TCP transport. Worker threads never access Lua or Unreal objects.
#define WIN32_LEAN_AND_MEAN
#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>
#include <atomic>
#include <deque>
#include <memory>
#include <mutex>
#include <string>
#include <vector>
#pragma comment(lib,"ws2_32.lib")
namespace {
constexpr size_t max_frame=65536, max_queue=524288;
struct Connection {
    std::atomic<bool> cancel{false};std::atomic<int> status{1};
    std::mutex mutex;std::deque<std::string> outgoing,incoming;
    std::string builder,message;size_t out_bytes=0,in_bytes=0;
    std::string ip;unsigned short port;
};
std::mutex global_mutex;std::shared_ptr<Connection> active;
std::atomic<unsigned> workers{0};int marker;
struct Work {std::shared_ptr<Connection> connection;HMODULE module;};
std::shared_ptr<Connection> current() {std::lock_guard<std::mutex> lock(global_mutex);return active;}
void run(const std::shared_ptr<Connection>& c) {
    WSADATA data{};if(WSAStartup(MAKEWORD(2,2),&data)) {c->status=-1;return;}
    SOCKET socket_handle=socket(AF_INET,SOCK_STREAM,IPPROTO_TCP);
    if(socket_handle==INVALID_SOCKET) {WSACleanup();c->status=-2;return;}
    int error=0;
    try {
        u_long nonblocking=1;if(ioctlsocket(socket_handle,FIONBIO,&nonblocking))throw 2;
        BOOL no_delay=TRUE;setsockopt(socket_handle,IPPROTO_TCP,TCP_NODELAY,reinterpret_cast<char*>(&no_delay),sizeof no_delay);
        sockaddr_in address{};address.sin_family=AF_INET;address.sin_port=htons(c->port);
        if(inet_pton(AF_INET,c->ip.c_str(),&address.sin_addr)!=1)throw 2;
        int result=connect(socket_handle,reinterpret_cast<sockaddr*>(&address),sizeof address);
        if(result==SOCKET_ERROR&&WSAGetLastError()!=WSAEWOULDBLOCK)throw 2;
        const ULONGLONG deadline=GetTickCount64()+5000;
        while(result==SOCKET_ERROR&&!c->cancel) {
            fd_set write,error_set;FD_ZERO(&write);FD_ZERO(&error_set);FD_SET(socket_handle,&write);FD_SET(socket_handle,&error_set);
            timeval timeout{0,20000};int ready=select(0,nullptr,&write,&error_set,&timeout);
            if(ready==SOCKET_ERROR||FD_ISSET(socket_handle,&error_set))throw 2;
            if(FD_ISSET(socket_handle,&write)) {int code=0,length=sizeof code;getsockopt(socket_handle,SOL_SOCKET,SO_ERROR,reinterpret_cast<char*>(&code),&length);if(code)throw 2;result=0;}
            if(GetTickCount64()>deadline)throw 3;
        }
        if(!c->cancel)c->status=2;
        std::string input,output;size_t sent=0;
        while(!c->cancel) {
            if(output.empty()) {std::lock_guard<std::mutex> lock(c->mutex);if(!c->outgoing.empty()) {output=std::move(c->outgoing.front());c->out_bytes-=output.size();c->outgoing.pop_front();sent=0;}}
            fd_set read,write,error_set;FD_ZERO(&read);FD_ZERO(&write);FD_ZERO(&error_set);FD_SET(socket_handle,&read);FD_SET(socket_handle,&error_set);
            if(!output.empty())FD_SET(socket_handle,&write);
            timeval timeout{0,20000};int ready=select(0,&read,output.empty()?nullptr:&write,&error_set,&timeout);
            if(ready==SOCKET_ERROR||FD_ISSET(socket_handle,&error_set))throw 4;
            if(!output.empty()&&FD_ISSET(socket_handle,&write)) {
                int n=send(socket_handle,output.data()+sent,static_cast<int>(output.size()-sent),0);
                if(n>0) {sent+=n;if(sent==output.size())output.clear();}
                else if(n==0||WSAGetLastError()!=WSAEWOULDBLOCK)throw 4;
            }
            if(FD_ISSET(socket_handle,&read)) {
                char buffer[8192];int n=recv(socket_handle,buffer,sizeof buffer,0);
                if(!n)break;
                if(n<0) {if(WSAGetLastError()==WSAEWOULDBLOCK)continue;throw 4;}
                input.append(buffer,n);
                while(input.size()>=4) {
                    const unsigned char* p=reinterpret_cast<const unsigned char*>(input.data());
                    size_t length=(size_t(p[0])<<24)|(size_t(p[1])<<16)|(size_t(p[2])<<8)|p[3];
                    if(!length||length>max_frame)throw 5;
                    if(input.size()<length+4)break;
                    std::lock_guard<std::mutex> lock(c->mutex);
                    if(c->incoming.size()>=64||c->in_bytes+length>max_queue)throw 6;
                    c->incoming.emplace_back(input.data()+4,length);c->in_bytes+=length;input.erase(0,length+4);
                }
                if(input.size()>max_frame+4)throw 5;
            }
        }
    }catch(int code) {error=code;}catch(...) {error=99;}
    shutdown(socket_handle,SD_BOTH);closesocket(socket_handle);WSACleanup();
    c->status=c->cancel?0:(error?-error:0);
}
DWORD WINAPI thread_main(void* pointer) {
    std::unique_ptr<Work> work(static_cast<Work*>(pointer));HMODULE module=work->module;
    run(work->connection);work.reset();workers--;
    FreeLibraryAndExitThread(module,0);
}
bool start(const std::string& endpoint) {
    if(workers>=4)return false;
    auto split=endpoint.find(':');if(split==std::string::npos||split>15)return false;
    std::string ip=endpoint.substr(0,split),port_text=endpoint.substr(split+1);
    if(ip.empty()||port_text.empty()||port_text.size()>5||ip.find_first_not_of("0123456789.")!=std::string::npos||port_text.find_first_not_of("0123456789")!=std::string::npos)return false;
    unsigned port=std::stoul(port_text);if(port<1024||port>65535)return false;
    std::lock_guard<std::mutex> lock(global_mutex);if(active&&active->status>0)return false;
    auto c=std::make_shared<Connection>();c->ip=ip;c->port=static_cast<unsigned short>(port);
    HMODULE module=nullptr;
    if(!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS,reinterpret_cast<LPCWSTR>(&marker),&module))return false;
    auto work=std::make_unique<Work>();work->connection=c;work->module=module;workers++;
    HANDLE thread=CreateThread(nullptr,0,thread_main,work.get(),0,nullptr);
    if(!thread) {workers--;FreeLibrary(module);return false;}
    work.release();CloseHandle(thread);active=c;return true;
}
// Same Lua 5.4 integer TValue ABI as the Framework's tested local service.
using Word=unsigned long long;
bool integer(void* state,unsigned index,Word& value) {
    if(!state)return false;
    auto call=*reinterpret_cast<Word*>(static_cast<char*>(state)+0x20),frame=*reinterpret_cast<Word*>(call);
    auto top=*reinterpret_cast<Word*>(static_cast<char*>(state)+0x10);
    if(top<frame||(top-frame)/16<=index)return false;
    auto slot=frame+16ull*index;if(*reinterpret_cast<unsigned char*>(slot+8)!=3)return false;
    value=*reinterpret_cast<Word*>(slot);return true;
}
int result(void* state,long long value) {
    auto& top=*reinterpret_cast<Word*>(static_cast<char*>(state)+0x10);
    *reinterpret_cast<long long*>(top)=value;*reinterpret_cast<unsigned char*>(top+8)=3;top+=16;return 1;
}
bool bytes(void* state,std::string& value,unsigned max) {
    Word count;if(!integer(state,1,count)||!count||count>max)return false;
    for(unsigned i=0;i<count;i++) {Word byte;if(!integer(state,i+2,byte)||byte>255)return false;value+=static_cast<char>(byte);}
    return true;
}
int invoke(void* state,int op) noexcept {
    try {
        if(op==0) {Word magic;return result(state,integer(state,1,magic)&&magic==0x465431?1:0);}
        if(op==1) {std::string endpoint;return result(state,bytes(state,endpoint,32)&&start(endpoint)?1:0);}
        auto c=current();
        if(op==2)return result(state,c?c->status.load():0);
        if(op==3) {if(c)c->cancel=true;{std::lock_guard<std::mutex> lock(global_mutex);active.reset();}return result(state,1);}
        if(!c)return result(state,0);
        std::lock_guard<std::mutex> lock(c->mutex);
        if(op==4) {c->builder.clear();return result(state,c->status==2?1:0);}
        if(op==5) {std::string chunk;if(c->status!=2||!bytes(state,chunk,256)||c->builder.size()+chunk.size()>max_frame)return result(state,0);c->builder+=chunk;return result(state,1);}
        if(op==6) {
            size_t n=c->builder.size();if(c->status!=2||!n||c->out_bytes+n+4>max_queue)return result(state,0);
            std::string wire;wire+=char(n>>24);wire+=char(n>>16);wire+=char(n>>8);wire+=char(n);wire+=c->builder;c->builder.clear();
            c->out_bytes+=wire.size();c->outgoing.push_back(std::move(wire));return result(state,1);
        }
        if(op==7) {
            if(c->message.empty()&&!c->incoming.empty()) {c->message=std::move(c->incoming.front());c->in_bytes-=c->message.size();c->incoming.pop_front();}
            return result(state,c->message.size());
        }
        if(op==8) {Word index;if(!integer(state,1,index)||index>=c->message.size())return result(state,-1);return result(state,static_cast<unsigned char>(c->message[size_t(index)]));}
        if(op==9) {c->message.clear();return result(state,1);}
        return result(state,0);
    }catch(...) {return result(state,-99);}
}
}
#define ENTRY(name,op) extern "C" __declspec(dllexport) int name(void* state) {__try {return invoke(state,op);}__except(EXCEPTION_EXECUTE_HANDLER){return 0;}}
ENTRY(ft_probe,0)
ENTRY(ft_connect,1)
ENTRY(ft_status,2)
ENTRY(ft_close,3)
ENTRY(ft_begin,4)
ENTRY(ft_append,5)
ENTRY(ft_commit,6)
ENTRY(ft_poll,7)
ENTRY(ft_byte,8)
ENTRY(ft_drop,9)
