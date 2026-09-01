/*
 * pen-debugger.c -- Monitor em tempo real com HOTPLUG (inotify) de eventos da Dell Active Pen
 */

#define _GNU_SOURCE
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <linux/input.h>
#include <poll.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/inotify.h>
#include <sys/ioctl.h>
#include <sys/time.h>
#include <unistd.h>

#define MAX_FDS 32

struct Dev {
    int fd;
    char name[256];
    char path[64];
};

static struct Dev devs[MAX_FDS];
static int num_devs = 0;
static FILE *logfile = NULL;

#define LOG_MSG(...) do { \
    printf(__VA_ARGS__); \
    if (logfile) { fprintf(logfile, __VA_ARGS__); fflush(logfile); } \
    fflush(stdout); \
} while(0)

static void check_and_add_device(const char *path) {
    for (int i = 0; i < num_devs; i++) {
        if (strcmp(devs[i].path, path) == 0) return; // já adicionado
    }

    int fd = open(path, O_RDONLY | O_NONBLOCK);
    if (fd < 0) return;

    char name[256] = "";
    if (ioctl(fd, EVIOCGNAME(sizeof(name)), name) >= 0) {
        bool is_bt = (strstr(name, "Dell Active Pen") != NULL || strstr(name, "PN579X") != NULL);
        bool is_stylus = (strstr(name, "Stylus") != NULL || strstr(name, "WCOM") != NULL || strstr(name, "wcom") != NULL);

        if (is_bt || is_stylus) {
            if (num_devs < MAX_FDS) {
                devs[num_devs].fd = fd;
                strncpy(devs[num_devs].name, name, sizeof(devs[num_devs].name) - 1);
                strncpy(devs[num_devs].path, path, sizeof(devs[num_devs].path) - 1);
                LOG_MSG("⚡ [DISPOSITIVO CONECTADO] %s -> %s\n", path, name);
                num_devs++;
                return;
            }
        }
    }
    close(fd);
}

static void scan_all_devices(void) {
    DIR *dir = opendir("/dev/input");
    if (!dir) return;
    struct dirent *e;
    while ((e = readdir(dir)) != NULL) {
        if (strncmp(e->d_name, "event", 5) != 0) continue;
        char path[64];
        snprintf(path, sizeof(path), "/dev/input/%s", e->d_name);
        check_and_add_device(path);
    }
    closedir(dir);
}

int main(int argc, char **argv) {
    int duration_sec = 180;
    if (argc > 1) {
        duration_sec = atoi(argv[1]);
        if (duration_sec < 5) duration_sec = 180;
    }

    logfile = fopen("/tmp/pen-debug.log", "w");

    LOG_MSG("==================================================================\n");
    LOG_MSG("🔍 PEN DEBUGGER COM HOTPLUG INICIADO (Duração: %d s)\n", duration_sec);
    LOG_MSG("Escutando /dev/input para eventos da caneta e reconexões BLE...\n");
    LOG_MSG("==================================================================\n\n");

    int inotify_fd = inotify_init1(IN_NONBLOCK);
    if (inotify_fd >= 0) {
        inotify_add_watch(inotify_fd, "/dev/input", IN_CREATE);
    }

    scan_all_devices();

    struct timeval start, now;
    gettimeofday(&start, NULL);

    while (1) {
        gettimeofday(&now, NULL);
        long elapsed = now.tv_sec - start.tv_sec;
        if (elapsed >= duration_sec) {
            LOG_MSG("\n⏱️ Tempo limite de %d segundos atingido. Fim da captura.\n", duration_sec);
            break;
        }

        struct pollfd pfds[MAX_FDS + 1];
        int pcount = 0;

        if (inotify_fd >= 0) {
            pfds[pcount].fd = inotify_fd;
            pfds[pcount].events = POLLIN;
            pcount++;
        }

        for (int i = 0; i < num_devs; i++) {
            pfds[pcount].fd = devs[i].fd;
            pfds[pcount].events = POLLIN;
            pcount++;
        }

        int ret = poll(pfds, pcount, 300);
        if (ret < 0) {
            if (errno == EINTR) continue;
            break;
        }

        // Verifica inotify para novos dispositivos criados
        if (inotify_fd >= 0 && (pfds[0].revents & POLLIN)) {
            char ibuf[1024];
            while (read(inotify_fd, ibuf, sizeof(ibuf)) > 0) {}
            scan_all_devices();
        }

        int dev_offset = (inotify_fd >= 0) ? 1 : 0;
        for (int i = 0; i < num_devs; i++) {
            if (pfds[dev_offset + i].revents & (POLLERR | POLLHUP | POLLNVAL)) {
                // Dispositivo desconectou
                LOG_MSG("🔌 [DISPOSITIVO DESCONECTADO] %s (%s)\n", devs[i].path, devs[i].name);
                close(devs[i].fd);
                for (int k = i; k < num_devs - 1; k++) {
                    devs[k] = devs[k + 1];
                }
                num_devs--;
                i--;
                continue;
            }

            if (pfds[dev_offset + i].revents & POLLIN) {
                struct input_event ev[64];
                ssize_t n = read(devs[i].fd, ev, sizeof(ev));
                if (n <= 0) continue;
                int count = n / sizeof(struct input_event);

                for (int j = 0; j < count; j++) {
                    if (ev[j].type == EV_KEY) {
                        const char *state_str = (ev[j].value == 1) ? "PRESSIONADO (DOWN)" :
                                                (ev[j].value == 0) ? "SOLTO (UP)" : "REPETINDO (REPEAT)";
                        LOG_MSG("🎯 [EVENTO TECLA/BOTÃO] Origem: [%s] Code: %d (0x%x) -> %s\n",
                               devs[i].name, ev[j].code, ev[j].code, state_str);
                    } else if (ev[j].type == EV_MSC && ev[j].code == MSC_SCAN) {
                        LOG_MSG("📡 [SCANCODE BRUTO] Origem: [%s] Scancode: 0x%x (%d)\n",
                               devs[i].name, ev[j].value, ev[j].value);
                    } else if (ev[j].type == EV_ABS) {
                        if (ev[j].code == ABS_PRESSURE || ev[j].code == ABS_DISTANCE) {
                            LOG_MSG("✏️ [DIGITALIZADOR PRESSÃO/DISTÂNCIA] Origem: [%s] Code: %d -> Valor: %d\n",
                                   devs[i].name, ev[j].code, ev[j].value);
                        } else if (ev[j].code == ABS_X || ev[j].code == ABS_Y) {
                            // Limita log de coordenadas X/Y
                            static int coord_counter = 0;
                            if ((++coord_counter % 20) == 0) {
                                LOG_MSG("📍 [COORDENADAS CANETA/TOQUE] Origem: [%s] %s: %d\n",
                                       devs[i].name, (ev[j].code == ABS_X) ? "X" : "Y", ev[j].value);
                            }
                        }
                    }
                }
            }
        }
    }

    for (int i = 0; i < num_devs; i++) {
        close(devs[i].fd);
    }
    if (inotify_fd >= 0) close(inotify_fd);
    if (logfile) fclose(logfile);
    return 0;
}
