#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <dirent.h>
#include <signal.h>
#include <poll.h>
#include <time.h>
#include <sys/ioctl.h>
#include <linux/input.h>
#include <linux/uinput.h>

#define MAX_STYLUS_DEVS 8
#define RELEASE_DEBOUNCE_MS 90

static volatile sig_atomic_t g_running = 1;

static void handle_signal(int sig) {
    (void)sig;
    g_running = 0;
}

static uint64_t get_time_ms(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (uint64_t)ts.tv_sec * 1000 + (uint64_t)ts.tv_nsec / 1000000;
}

static int create_uinput_device(int max_x, int max_y) {
    int fd = open("/dev/uinput", O_WRONLY | O_NONBLOCK);
    if (fd < 0) return -1;

    ioctl(fd, UI_SET_EVBIT, EV_KEY);
    ioctl(fd, UI_SET_KEYBIT, BTN_LEFT);
    ioctl(fd, UI_SET_EVBIT, EV_ABS);
    ioctl(fd, UI_SET_ABSBIT, ABS_X);
    ioctl(fd, UI_SET_ABSBIT, ABS_Y);
    ioctl(fd, UI_SET_EVBIT, EV_SYN);

    struct uinput_setup usetup;
    memset(&usetup, 0, sizeof(usetup));
    usetup.id.bustype = BUS_VIRTUAL;
    usetup.id.vendor  = 0x1234;
    usetup.id.product = 0x5678;
    strncpy(usetup.name, "omarchy-pen-slurp-bridge-pointer", sizeof(usetup.name) - 1);

    struct uinput_abs_setup abs_x_setup;
    memset(&abs_x_setup, 0, sizeof(abs_x_setup));
    abs_x_setup.code = ABS_X;
    abs_x_setup.absinfo.minimum = 0;
    abs_x_setup.absinfo.maximum = max_x > 0 ? max_x : 25920;
    abs_x_setup.absinfo.resolution = 100;
    ioctl(fd, UI_ABS_SETUP, &abs_x_setup);

    struct uinput_abs_setup abs_y_setup;
    memset(&abs_y_setup, 0, sizeof(abs_y_setup));
    abs_y_setup.code = ABS_Y;
    abs_y_setup.absinfo.minimum = 0;
    abs_y_setup.absinfo.maximum = max_y > 0 ? max_y : 17280;
    abs_y_setup.absinfo.resolution = 100;
    ioctl(fd, UI_ABS_SETUP, &abs_y_setup);

    if (ioctl(fd, UI_DEV_SETUP, &usetup) < 0) {
        close(fd);
        return -1;
    }
    if (ioctl(fd, UI_DEV_CREATE) < 0) {
        close(fd);
        return -1;
    }
    return fd;
}

static void emit_event(int uinput_fd, uint16_t type, uint16_t code, int32_t value) {
    struct input_event ev;
    memset(&ev, 0, sizeof(ev));
    ev.type = type;
    ev.code = code;
    ev.value = value;
    ssize_t written = write(uinput_fd, &ev, sizeof(ev));
    (void)written;
}

static void emit_syn(int uinput_fd) {
    emit_event(uinput_fd, EV_SYN, SYN_REPORT, 0);
}

static int find_stylus_devices(int fds[], int max_fds, int *out_max_x, int *out_max_y) {
    DIR *dir = opendir("/dev/input");
    if (!dir) return 0;

    struct dirent *entry;
    int count = 0;
    int detected_max_x = 0;
    int detected_max_y = 0;

    while ((entry = readdir(dir)) != NULL && count < max_fds) {
        if (strncmp(entry->d_name, "event", 5) != 0) continue;

        char path[1024];
        snprintf(path, sizeof(path), "/dev/input/%s", entry->d_name);

        int fd = open(path, O_RDONLY | O_NONBLOCK);
        if (fd < 0) continue;

        char name[256] = "Unknown";
        ioctl(fd, EVIOCGNAME(sizeof(name)), name);

        // Check if device name matches stylus, pen, or wacom tablet
        int is_stylus = 0;
        if (strcasestr(name, "stylus") || strcasestr(name, "pen")) {
            is_stylus = 1;
        } else if (strcasestr(name, "wacom") && !strcasestr(name, "mouse") && !strcasestr(name, "touch")) {
            is_stylus = 1;
        }

        if (is_stylus) {
            struct input_absinfo abs_x, abs_y;
            if (ioctl(fd, EVIOCGABS(ABS_X), &abs_x) >= 0 && abs_x.maximum > detected_max_x) {
                detected_max_x = abs_x.maximum;
            }
            if (ioctl(fd, EVIOCGABS(ABS_Y), &abs_y) >= 0 && abs_y.maximum > detected_max_y) {
                detected_max_y = abs_y.maximum;
            }
            fds[count++] = fd;
        } else {
            close(fd);
        }
    }
    closedir(dir);

    if (out_max_x) *out_max_x = detected_max_x > 0 ? detected_max_x : 25920;
    if (out_max_y) *out_max_y = detected_max_y > 0 ? detected_max_y : 17280;
    return count;
}

int main(int argc, char **argv) {
    (void)argc; (void)argv;

    signal(SIGINT, handle_signal);
    signal(SIGTERM, handle_signal);

    int stylus_fds[MAX_STYLUS_DEVS];
    int max_x = 25920, max_y = 17280;
    int num_devs = find_stylus_devices(stylus_fds, MAX_STYLUS_DEVS, &max_x, &max_y);
    if (num_devs <= 0) {
        return 1;
    }

    int uinput_fd = create_uinput_device(max_x, max_y);
    if (uinput_fd < 0) {
        for (int i = 0; i < num_devs; i++) close(stylus_fds[i]);
        return 1;
    }

    struct pollfd pfds[MAX_STYLUS_DEVS];
    for (int i = 0; i < num_devs; i++) {
        pfds[i].fd = stylus_fds[i];
        pfds[i].events = POLLIN;
    }

    struct input_event ev;
    int is_touching = 0;
    uint64_t release_deadline = 0;
    int current_x = -1, current_y = -1;

    while (g_running) {
        int ret = poll(pfds, num_devs, 10);
        uint64_t now = get_time_ms();

        if (ret > 0) {
            for (int i = 0; i < num_devs; i++) {
                if (pfds[i].revents & POLLIN) {
                    while (read(pfds[i].fd, &ev, sizeof(ev)) == sizeof(ev)) {
                        if (ev.type == EV_ABS) {
                            if (ev.code == ABS_X) {
                                current_x = ev.value;
                                emit_event(uinput_fd, EV_ABS, ABS_X, current_x);
                            } else if (ev.code == ABS_Y) {
                                current_y = ev.value;
                                emit_event(uinput_fd, EV_ABS, ABS_Y, current_y);
                            }
                        } else if (ev.type == EV_KEY && ev.code == BTN_TOUCH) {
                            if (ev.value) {
                                // Touch down or touch active: cancel any pending release deadline
                                release_deadline = 0;
                                if (!is_touching) {
                                    is_touching = 1;
                                    if (current_x >= 0 && current_y >= 0) {
                                        emit_event(uinput_fd, EV_ABS, ABS_X, current_x);
                                        emit_event(uinput_fd, EV_ABS, ABS_Y, current_y);
                                    }
                                    emit_event(uinput_fd, EV_KEY, BTN_LEFT, 1);
                                    emit_syn(uinput_fd);
                                }
                            } else {
                                // Touch lifted: start debounce window instead of cutting instantly
                                if (is_touching && release_deadline == 0) {
                                    release_deadline = now + RELEASE_DEBOUNCE_MS;
                                }
                            }
                        } else if (ev.type == EV_SYN && ev.code == SYN_REPORT) {
                            if (is_touching) {
                                emit_syn(uinput_fd);
                            }
                        }
                    }
                }
            }
        }

        // Check if release debounce deadline expired
        if (is_touching && release_deadline > 0 && now >= release_deadline) {
            is_touching = 0;
            release_deadline = 0;
            emit_event(uinput_fd, EV_KEY, BTN_LEFT, 0);
            emit_syn(uinput_fd);
        }
    }

    if (is_touching) {
        emit_event(uinput_fd, EV_KEY, BTN_LEFT, 0);
        emit_syn(uinput_fd);
    }

    ioctl(uinput_fd, UI_DEV_DESTROY);
    close(uinput_fd);
    for (int i = 0; i < num_devs; i++) close(stylus_fds[i]);
    return 0;
}
