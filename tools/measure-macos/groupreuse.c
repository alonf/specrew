/* Is a process group's number given to a new process while a member of the group still lives and its leader has ended?
   A leader starts a member and ends. A second number, whose process ended and left no group, is the control. Then short
   processes are started one at a time until the numbers have gone round three times, or 400 s have passed. */
#include <errno.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

static pid_t reap(pid_t p) { int s; while (waitpid(p, &s, 0) < 0 && errno == EINTR) {} return p; }

int main(void) {
    int fd[2]; pid_t member = 0, leader, control, p, last = 0;
    long started = 0, failed = 0, group_seen = 0, control_seen = 0, next_to_group = 0; int rounds = 0;
    if (pipe(fd)) return 2;
    leader = fork();
    if (leader < 0) return 2;
    if (leader == 0) {
        setpgid(0, 0); pid_t m = fork();
        if (m == 0) { close(fd[0]); close(fd[1]); sleep(900); _exit(0); }
        if (write(fd[1], &m, sizeof m) != sizeof m) _exit(1);
        _exit(m < 0);
    }
    if (read(fd[0], &member, sizeof member) != sizeof member || member <= 0) return 2;
    reap(leader);
    control = fork(); if (control < 0) return 2; if (control == 0) _exit(0); reap(control);
    printf("leader %d ended, member %d lives in group %d; control number %d is free\n", leader, member, getpgid(member), control);
    if (getpgid(member) != leader || kill(leader, 0) == 0) { puts("SETUP FAILED"); kill(member, SIGKILL); return 2; }
    time_t t0 = time(NULL);
    while (rounds < 3 && time(NULL) - t0 < 400 && failed < 1000) {
        p = fork();
        if (p == 0) _exit(0);
        if (p < 0) { failed++; usleep(10000); continue; }
        started++;
        if (p == leader) { group_seen++; printf("GROUP NUMBER GIVEN AGAIN after %ld processes\n", started); }
        if (p == control) control_seen++;
        if (p == leader - 1 || p == leader + 1) next_to_group++;
        if (last > 50000 && p < 50000) { rounds++; printf("round %d after %ld processes: %d then %d\n", rounds, started, last, p); fflush(stdout); }
        last = p; reap(p);
    }
    printf("started %ld, failed %ld (%s), rounds %d, seconds %ld\n", started, failed, failed ? strerror(errno) : "none", rounds, (long)(time(NULL) - t0));
    printf("group number given again: %ld; a number beside it: %ld; control number given again: %ld\n", group_seen, next_to_group, control_seen);
    printf("member still in the group at the end: %s\n", getpgid(member) == leader ? "yes" : "NO");
    puts(rounds >= 2 && control_seen > 0 ? "VALID: the control number came back" : "NOT VALID: no statement about reuse can be made");
    kill(member, SIGKILL);
    return 0;
}
