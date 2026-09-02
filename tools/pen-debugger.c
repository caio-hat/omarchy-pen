/*
 * pen-debugger.c -- Real-time hotplug event monitor for Active Stylus & Digitizers
 * Pure stdout diagnostic utility (no file logging side-effects).
 */

#ifndef _GNU_SOURCE
#define _GNU_SOURCE
#endif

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
    char path[512];
};

static struct Dev devs[MAX_FDS];
static int num_devs = 0;

#define LOG_MSG(...) do { \
    printf(__VA_ARGS__); \
    fflush(stdout); \
} while(0)

static void check_and_add_device(const char *path) {
    for (int i = 0; i < num_devs; i++) {
        if (strcmp(devs[i].path, path) == 0) return;
    }

    int fd = open(path, O_RDONLY | O_NONBLOCK | O_CLOEXEC | O_NOFOLLOW);
    if (fd < 0) return;

    char name[256] = "";
    if (ioctl(fd, EVIOCGNAME(sizeof(name) - 1), name) >= 0) {
        bool is_bt = (strstr(name, "Active Pen") != NULL || strstr(name, "Stylus") != NULL || strstr(name, "Pen") != NULL);
        bool is_digitizer = (strstr(name, "WCOM") != NULL || strstr(name, "wcom") != NULL || strstr(name, "Stylus") != NULL || strstr(name, "Digitizer") != NULL);

        if (is_bt || is_digitizer) {
            if (num_devs < MAX_FDS) {
                devs[num_devs].fd = fd;
                snprintf(devs[num_devs].name, sizeof(devs[num_devs].name), "%s", name);
                snprintf(devs[num_devs].path, sizeof(devs[num_devs].path), "%s", path);
                LOG_MSG("⚡ [DEVICE CONNECTED] %s -> %s\n", path, name);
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
        if (strncmp(e->d_name, "event", 5) == 0) {
            char path[512];
            snprintf(path, sizeof(path), "/dev/input/%s", e->d_name);
            check_and_add_device(path);
        }
    }
    closedir(dir);
}

int main(int argc, char **argv) {
    int duration_sec = 30;
    if (argc > 1) {
        duration_sec = atoi(argv[1]);
        if (duration_sec < 1) duration_sec = 30;
        if (duration_sec > 300) duration_sec = 300;
    }

    LOG_MSG("====================================================\n");
    LOG_MSG("🔍 OMARCHY STYLUS REAL-TIME DIAGNOSTIC MONITOR\n");
    LOG_MSG("   Duration: %d seconds\n", duration_sec);
    LOG_MSG("====================================================\n\n");

    scan_all_devices();

    int inotify_fd = inotify_init1(IN_NONBLOCK | IN_CLOEXEC);
    if (inotify_fd >= 0) {
        inotify_add_watch(inotify_fd, "/dev/input", IN_CREATE);
    }

    struct timeval start, now;
    gettimeofday(&start, NULL);

    while (1) {
        gettimeofday(&now, NULL);
        long elapsed = now.tv_sec - start.tv_sec;
        if (elapsed >= duration_sec) {
            LOG_MSG("\n⏱️ Capture session ended after %d seconds.\n", duration_sec);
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

        int ret = poll(pfds, (nfds_t)pcount, 300);
        if (ret < 0) {
            if (errno == EINTR) continue;
            break;
        }

        if (inotify_fd >= 0 && (pfds[0].revents & POLLIN)) {
            char ibuf[1024];
            while (read(inotify_fd, ibuf, sizeof(ibuf)) > 0) {}
            scan_all_devices();
        }

        int dev_offset = (inotify_fd >= 0) ? 1 : 0;
        for (int i = 0; i < num_devs; i++) {
            if (pfds[dev_offset + i].revents & (POLLERR | POLLHUP | POLLNVAL)) {
                LOG_MSG("🔌 [DEVICE DISCONNECTED] %s (%s)\n", devs[i].path, devs[i].name);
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
                int count = (int)(n / sizeof(struct input_event));

                for (int j = 0; j < count; j++) {
                    if (ev[j].type == EV_KEY) {
                        const char *state_str = (ev[j].value == 1) ? "PRESSED (DOWN)" :
                                                (ev[j].value == 0) ? "RELEASED (UP)" : "REPEAT";
                        LOG_MSG("🎯 [KEY/BUTTON EVENT] Source: [%s] Code: %d (0x%x) -> %s\n",
                               devs[i].name, ev[j].code, ev[j].code, state_str);
                    } else if (ev[j].type == EV_MSC && ev[j].code == MSC_SCAN) {
                        LOG_MSG("📡 [RAW SCANCODE] Source: [%s] Scancode: 0x%x (%d)\n",
                               devs[i].name, ev[j].value, ev[j].value);
                    } else if (ev[j].type == EV_ABS) {
                        if (ev[j].code == ABS_PRESSURE || ev[j].code == ABS_DISTANCE) {
                            LOG_MSG("✏️ [DIGITIZER PRESSURE/DISTANCE] Source: [%s] Code: %d -> Value: %d\n",
                                   devs[i].name, ev[j].code, ev[j].value);
                        } else if (ev[j].code == ABS_X || ev[j].code == ABS_Y) {
                            static int coord_counter = 0;
                            if ((++coord_counter % 20) == 0) {
                                LOG_MSG("📍 [STYLUS POSITION] Source: [%s] %s: %d\n",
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
    return 0;
}
