// Background commands (the AI tools), so the interface never waits for them.
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <signal.h>
#include <spawn.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;
enum { JOBS = 8, ARGS = 48 };
typedef struct { _Atomic uint32_t state; _Atomic int pid; char *args, *in, *out, *dir; size_t args_n; } Job; // 0 free, 1 running, 2 ok, 3 failed
static Job jobs[JOBS];

static void *run(void *p) {
    Job *j = p;
    char *argv[ARGS + 1]; int n = 0;
    for (size_t i = 0; i < j->args_n && n < ARGS; i += strlen(j->args + i) + 1) argv[n++] = j->args + i;
    argv[n] = NULL;
    posix_spawn_file_actions_t fa; posix_spawnattr_t at;
    posix_spawn_file_actions_init(&fa); posix_spawnattr_init(&at);
    posix_spawn_file_actions_addopen(&fa, 0, j->in[0] ? j->in : "/dev/null", O_RDONLY, 0);
    posix_spawn_file_actions_addopen(&fa, 1, j->out[0] ? j->out : "/dev/null", O_WRONLY | O_CREAT | O_TRUNC, 0600);
    char err[1100]; snprintf(err, sizeof err, "%s.err", j->out);
    posix_spawn_file_actions_addopen(&fa, 2, j->out[0] ? err : "/dev/null", O_WRONLY | O_CREAT | O_TRUNC, 0600);
    if (j->dir[0]) posix_spawn_file_actions_addchdir_np(&fa, j->dir);
    // Its own process group, so cancelling stops the tool and anything it started.
    posix_spawnattr_setflags(&at, POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_CLOEXEC_DEFAULT);
    posix_spawnattr_setpgroup(&at, 0);
    pid_t pid = 0; int status = -1;
    int rc = n ? posix_spawnp(&pid, argv[0], &fa, &at, argv, environ) : EINVAL;
    if (!rc) {
        atomic_store(&j->pid, pid);
        while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {}
        atomic_store(&j->pid, 0);
    }
    posix_spawn_file_actions_destroy(&fa); posix_spawnattr_destroy(&at);
    free(j->args); free(j->in); free(j->out); free(j->dir);
    atomic_store(&j->state, !rc && WIFEXITED(status) && WEXITSTATUS(status) == 0 ? 2 : 3);
    return NULL;
}

// `args` is the command line, each argument ending in NUL. Returns the job's number plus one, or 0.
uint32_t sh_job_start(const uint8_t *args, size_t n, const char *in, const char *out, const char *dir) {
    if (!n || args[n - 1]) return 0;
    for (int i = 0; i < JOBS; i++) {
        if (atomic_load(&jobs[i].state)) continue;
        Job *j = &jobs[i];
        j->args = malloc(n); memcpy(j->args, args, n); j->args_n = n;
        j->in = strdup(in); j->out = strdup(out); j->dir = strdup(dir);
        atomic_store(&j->state, 1);
        pthread_t t;
        if (pthread_create(&t, NULL, run, j)) { atomic_store(&j->state, 0); return 0; }
        pthread_detach(t);
        return (uint32_t)i + 1;
    }
    return 0;
}

// 1 while running, then 2 (worked) or 3 (failed) exactly once.
uint32_t sh_job_poll(uint32_t id) {
    if (!id || id > JOBS) return 0;
    uint32_t s = atomic_load(&jobs[id - 1].state);
    if (s > 1) atomic_store(&jobs[id - 1].state, 0);
    return s;
}

void sh_job_stop(uint32_t id) {
    if (!id || id > JOBS) return;
    int pid = atomic_load(&jobs[id - 1].pid);
    if (pid > 0) kill(-pid, SIGTERM);
}

void sh_set_path(const char *path) { setenv("PATH", path, 1); }
