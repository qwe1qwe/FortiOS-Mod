/* /sbin/init: statischer Wrapper. init.real wird PID 1, Helferkind oeffnet ttyS0. */
#include <unistd.h>
#include <sys/stat.h>
#include <fcntl.h>
#include <stdlib.h>
extern char **environ;
static void on_tty(const char *p, char *const a[]){
    setsid();
    int fd=open("/dev/ttyS0",O_RDWR);
    if(fd>=0){dup2(fd,0);dup2(fd,1);dup2(fd,2); if(fd>2) close(fd);}
    execve(p,a,environ); _exit(127);
}
static void helper(void){
    struct stat st; setsid();
    for(;;){ if(stat("/bin/sh",&st)==0) break; sleep(1); }
    if(fork()==0){ char *a[]={"/bin/db-start",0}; on_tty(a[0],a); }
    if(fork()==0){ char *a[]={"/bin/sh",0};    on_tty("/bin/sh",a); }
    for(;;) sleep(3600);
}
int main(int argc, char **argv){
    putenv("PATH=/bin:/sbin:/usr/bin:/usr/sbin");
    if(fork()==0) helper();
    execv("/sbin/init.real", argv); _exit(127);
}
