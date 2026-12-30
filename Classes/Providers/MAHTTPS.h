#pragma once
#include <curl/curl.h>

#define MA_DEFAULT_USER_AGENT "Mozilla/5.0 (iPad; CPU OS 7_1_2 like Mac OS X) AppleWebKit/537.51.2 (KHTML, like Gecko) Version/7.0 Mobile/11D257 Safari/9537.53"

// Shared by MintAI and the host-side HTTPS smoke test. Never retry a POST with
// another transport. Redirects are only for unauthenticated image downloads.
static inline CURLcode MAConfigureHTTPS(CURL *curl, const char *url, const char *roots,
                                       long timeout, int allowRedirects, const char *userAgent) {
	if (!roots || !*roots) return CURLE_SSL_CACERT_BADFILE;
#define MA_SET(option, value) do { \
	CURLcode rc = curl_easy_setopt(curl, option, value); \
	if (rc != CURLE_OK) return rc; \
} while (0)
	MA_SET(CURLOPT_PROTOCOLS_STR, "https");
	MA_SET(CURLOPT_REDIR_PROTOCOLS_STR, "https");
	MA_SET(CURLOPT_FOLLOWLOCATION, allowRedirects ? 1L : 0L);
	MA_SET(CURLOPT_MAXREDIRS, 4L);
	MA_SET(CURLOPT_DISALLOW_USERNAME_IN_URL, 1L);
	MA_SET(CURLOPT_URL, url);
	MA_SET(CURLOPT_NOSIGNAL, 1L);
	MA_SET(CURLOPT_CONNECTTIMEOUT, 20L);
	MA_SET(CURLOPT_TIMEOUT, timeout > 0 ? timeout : 60L);
	MA_SET(CURLOPT_SSLVERSION, (long)CURL_SSLVERSION_TLSv1_2);
	MA_SET(CURLOPT_CAINFO, roots);
	MA_SET(CURLOPT_SSL_VERIFYPEER, 1L);
	MA_SET(CURLOPT_SSL_VERIFYHOST, 2L);
	MA_SET(CURLOPT_USERAGENT, userAgent);
#undef MA_SET
	return CURLE_OK;
}
