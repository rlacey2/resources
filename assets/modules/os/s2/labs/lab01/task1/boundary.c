#define _GNU_SOURCE
#include <stdio.h>
#include <sys/syscall.h>
#include <time.h>
#include <unistd.h>

static long ns_diff(struct timespec a, struct timespec b) {
    return (b.tv_sec - a.tv_sec) * 1000000000L + (b.tv_nsec - a.tv_nsec);
}
__attribute__((noinline)) static long user_fn(long x) {
    asm volatile("" : "+r"(x));
    return x + 1;
}

int main(void) {
    const int N = 1000000;
    struct timespec t0, t1;
    volatile long sink = 0;
    clock_gettime(CLOCK_MONOTONIC, &t0);
    for (int i = 0; i < N; i++) sink += user_fn(i);
    clock_gettime(CLOCK_MONOTONIC, &t1);
    printf("user_fn avg: %.1f ns\n", (double)ns_diff(t0, t1) / N);
    clock_gettime(CLOCK_MONOTONIC, &t0);
    for (int i = 0; i < N; i++) sink += syscall(SYS_getpid);
    clock_gettime(CLOCK_MONOTONIC, &t1);
    printf("SYS_getpid avg: %.1f ns\n", (double)ns_diff(t0, t1) / N);
    return 0;
}
