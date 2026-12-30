#include "../Classes/Providers/MAHTTPS.h"
#include <stdio.h>
#include <string.h>

static size_t discard(char *p, size_t size, size_t n, void *ctx) {
	(void)p; (void)ctx;
	return size * n;
}

int main(int argc, char **argv) {
	if (argc < 3 || curl_global_init(CURL_GLOBAL_DEFAULT)) return 2;
	puts(curl_version());
	int failures = 0;
	for (int i = 2; i < argc; ++i) {
		CURL *curl = curl_easy_init();
		if (!curl) return 2;
		char message[CURL_ERROR_SIZE] = {0};
		curl_easy_setopt(curl, CURLOPT_ERRORBUFFER, message);
		curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, discard);
		int post = !strncmp(argv[i], "https://localhost:", 18) && !strstr(argv[i], "/image");
		CURLcode rc = MAConfigureHTTPS(curl, argv[i], argv[1], 15, !post, MA_DEFAULT_USER_AGENT);
		if (!rc && post) {
			curl_easy_setopt(curl, CURLOPT_POSTFIELDSIZE_LARGE, (curl_off_t)2);
			curl_easy_setopt(curl, CURLOPT_POSTFIELDS, "{}");
		}
		if (!rc) rc = curl_easy_perform(curl);
		long status = 0;
		curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &status);
		printf("%s: curl=%d HTTP=%ld %s\n", argv[i], (int)rc, status, message);
		if (rc || !status) ++failures;
		curl_easy_cleanup(curl);
	}
	curl_global_cleanup();
	return failures ? 1 : 0;
}
