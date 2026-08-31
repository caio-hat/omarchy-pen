#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <dirent.h>
#include <signal.h>
#include <poll.h>
#include <linux/input.h>
#include <linux/uinput.h>

#define MAX_STYLUS_DEVS 8

static volatile sig_atomic_t g_running = 1;

static void handle_signal(int sig) {
    (void)sig;
    g_running = 0;
}

static int create_uinput_pointer(void) {
    int fd = open("/dev/uinput", O_WRONLY | O_NONBLOCK);
    if (fd < 0) return -1;

    ioctl(fd, UI_SET_EVBIT, EV_KEY);
    ioctl(fd, UI_SET_KEYBIT, BTN_LEFT);
    ioctl(fd, UI_SET_EVBIT, EV_SYN);

    struct uinput_setup usetup;
    memset(&usetup, 0, sizeof(usetup));
    usetup.id.bustype = BUS_VIRTUAL;
    usetup.id.vendor  = 0x1234;
    usetup.id.product = 0x5678;
    strncpy(usetup.name, "omarchy-pen-slurp-bridge-pointer", sizeof(usetup.name) - 1);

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

static void emit_left_click(int uinput_fd, int value) {
    struct input_event ev[2];
    memset(ev, 0, sizeof(ev));

    ev[0].type = EV_KEY;
    ev[0].code = BTN_LEFT;
    ev[0].value = value ? 1 : 0;

    ev[1].type = EV_SYN;
    ev[1].code = SYN_REPORT;
    ev[1].value = 0;

    ssize_t written = write(uinput_fd, ev, sizeof(ev));
    (void)written;
}

static int find_stylus_devices(int fds[], int max_fds) {
    DIR *dir = opendir("/dev/input");
    if (!dir) return 0;

    struct dirent *entry;
    int count = 0;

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
            fds[count++] = fd;
        } else {
            close(fd);
        }
    }
    closedir(dir);
    return count;
}

int main(int argc, char **argv) {
    (void)argc; (void)argv;

    signal(SIGINT, handle_signal);
    signal(SIGTERM, handle_signal);

    int stylus_fds[MAX_STYLUS_DEVS];
    int num_devs = find_stylus_devices(stylus_fds, MAX_STYLUS_DEVS);
    if (num_devs <= 0) {
        return 1;
    }

    int uinput_fd = create_uinput_pointer();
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

    while (g_running) {
        int ret = poll(pfds, num_devs, 100);
        if (ret > 0) {
            for (int i = 0; i < num_devs; i++) {
                if (pfds[i].revents & POLLIN) {
                    while (read(pfds[i].fd, &ev, sizeof(ev)) == sizeof(ev)) {
                        if (ev.type == EV_KEY && ev.code == BTN_TOUCH) {
                            if (ev.value && !is_touching) {
                                is_touching = 1;
                                emit_left_click(uinput_fd, 1);
                            } else if (!ev.value && is_touching) {
                                is_touching = 0;
                                emit_left_click(uinput_fd, 0);
                            }
                        }
                    }
                }
            }
        }
    }

    if (is_touching) {
        emit_left_click(uinput_fd, 0);
    }

    ioctl(uinput_fd, UI_DEV_DESTROY);
    close(uinput_fd);
    for (int i = 0; i < num_devs; i++) close(stylus_fds[i]);
    return 0;
}
