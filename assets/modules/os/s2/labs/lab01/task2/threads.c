#define _GNU_SOURCE
#include <pthread.h>
#include <stdio.h>
#include <sys/syscall.h>
#include <unistd.h>

static int shared_val = 10;

static void *worker(void *arg) {
    int id = *(int *)arg;
    shared_val += 1;
    printf("worker %d: pid=%ld tid=%ld &shared=%p val=%d\n",
           id, (long)getpid(), (long)syscall(SYS_gettid),
           (void *)&shared_val, shared_val);
    sleep(3);
    return NULL;
}

int main(void) {
    pthread_t t[2];
    int ids[2] = {1, 2};
    for (int i = 0; i < 2; i++) pthread_create(&t[i], NULL, worker, &ids[i]);
    sleep(30); // 30 second delay
    for (int i = 0; i < 2; i++) pthread_join(t[i], NULL);
    return 0;
}
