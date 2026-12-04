#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <sys/wait.h>
#include <unistd.h>

#include <wayland-client.h>

#include "security-context-v1-client-protocol.h"

static struct wp_security_context_manager_v1 *manager;

static void registry_global(void *data, struct wl_registry *registry, uint32_t name, const char *interface,
                            uint32_t version) {
	(void)data;
	(void)version;
	if (strcmp(interface, wp_security_context_manager_v1_interface.name) == 0)
		manager = wl_registry_bind(registry, name, &wp_security_context_manager_v1_interface, 1);
}

static void registry_global_remove(void *data, struct wl_registry *registry, uint32_t name) {
	(void)data;
	(void)registry;
	(void)name;
}

static const struct wl_registry_listener registry_listener = {
	.global = registry_global,
	.global_remove = registry_global_remove,
};

static int usage(const char *argv0) {
	fprintf(stderr, "usage: %s [--detach] SOCKET APP_ID -- COMMAND [ARG]...\n", argv0);
	return 2;
}

static int listen_on(const char *path) {
	struct sockaddr_un addr = {.sun_family = AF_UNIX};
	if (strlen(path) >= sizeof addr.sun_path) {
		fprintf(stderr, "%s: socket path too long\n", path);
		return -1;
	}
	strcpy(addr.sun_path, path);

	int fd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
	if (fd < 0 || bind(fd, (struct sockaddr *)&addr, sizeof addr) < 0 || listen(fd, SOMAXCONN) < 0) {
		perror(path);
		return -1;
	}
	return fd;
}

static int register_context(const char *path, const char *app_id, int *hangup_fd) {
	struct wl_display *display = wl_display_connect(NULL);
	if (!display) {
		fprintf(stderr, "cannot connect to the Wayland compositor\n");
		return -1;
	}

	struct wl_registry *registry = wl_display_get_registry(display);
	wl_registry_add_listener(registry, &registry_listener, NULL);
	if (wl_display_roundtrip(display) < 0 || !manager) {
		fprintf(stderr, "compositor does not offer wp_security_context_manager_v1\n");
		wl_display_disconnect(display);
		return -1;
	}

	int listen_fd = listen_on(path);
	if (listen_fd < 0) {
		wl_display_disconnect(display);
		return -1;
	}

	int close_fds[2];
	if (pipe2(close_fds, O_CLOEXEC) < 0) {
		perror("pipe2");
		close(listen_fd);
		unlink(path);
		wl_display_disconnect(display);
		return -1;
	}

	struct wp_security_context_v1 *context =
		wp_security_context_manager_v1_create_listener(manager, listen_fd, close_fds[0]);
	wp_security_context_v1_set_sandbox_engine(context, "bubblewrap");
	wp_security_context_v1_set_app_id(context, app_id);
	wp_security_context_v1_commit(context);
	wp_security_context_v1_destroy(context);

	int ok = wl_display_roundtrip(display) >= 0;
	wl_display_disconnect(display);
	close(listen_fd);
	close(close_fds[0]);

	if (!ok) {
		fprintf(stderr, "compositor rejected the security context\n");
		close(close_fds[1]);
		unlink(path);
		return -1;
	}

	*hangup_fd = close_fds[1];
	return 0;
}

static int detach(void) {
	pid_t pid = fork();
	if (pid < 0) {
		perror("fork");
		return -1;
	}
	if (pid > 0)
		_exit(0);

	if (setsid() < 0)
		return -1;

	int null_fd = open("/dev/null", O_RDWR | O_CLOEXEC);
	if (null_fd < 0)
		return -1;
	for (int fd = STDIN_FILENO; fd <= STDERR_FILENO; fd++)
		dup2(null_fd, fd);
	close(null_fd);
	return 0;
}

int main(int argc, char **argv) {
	int arg = 1;
	int detached = 0;
	if (arg < argc && strcmp(argv[arg], "--detach") == 0) {
		detached = 1;
		arg++;
	}
	if (argc - arg < 4 || strcmp(argv[arg + 2], "--") != 0)
		return usage(argv[0]);

	const char *path = argv[arg];
	const char *app_id = argv[arg + 1];
	char **command = argv + arg + 3;

	int hangup_fd;
	if (register_context(path, app_id, &hangup_fd) < 0)
		return 1;

	if (detached && detach() < 0) {
		unlink(path);
		return 1;
	}

	pid_t child = fork();
	if (child < 0) {
		perror("fork");
		unlink(path);
		return 1;
	}
	if (child == 0) {
		execvp(command[0], command);
		perror(command[0]);
		_exit(127);
	}

	int status;
	while (waitpid(child, &status, 0) < 0) {
		if (errno != EINTR) {
			status = 1 << 8;
			break;
		}
	}

	unlink(path);
	close(hangup_fd);
	return WIFEXITED(status) ? WEXITSTATUS(status) : 128 + WTERMSIG(status);
}
