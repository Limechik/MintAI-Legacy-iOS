#import "MAHTTPClient.h"
#import "MAHTTPS.h"
#import "MALocalization.h"

// Приватный класс-метод, используется из MAHTTPTask ниже до того, как
// компилятор дойдёт до @implementation MAHTTPClient — без этого forward
// declaration clang не знает про такой селектор у класса и падает с
// "no known class method for selector 'activeTasks'".
@interface MAHTTPClient (Private)
+ (NSMutableSet *)activeTasks;
@end

// Один запрос = один MAHTTPTask. Объект держит сам себя живым через
// [MAHTTPClient activeTasks] на время выполнения запроса (ARC освободит
// его сразу после didFailWithError:/connectionDidFinishLoading:, если
// не задержать этим множеством).
@interface MAHTTPTask : NSObject <NSURLConnectionDataDelegate, MACancellableRequest>
@property (nonatomic, assign) BOOL restrictedRequest;
@property (atomic, assign) BOOL cancelled;
@property (nonatomic, assign) BOOL overflow;
@property (nonatomic, strong) NSURLConnection *connection;
@property (nonatomic, strong) NSMutableData *receivedData;
@property (nonatomic, strong) NSURLResponse *response;
@property (nonatomic, copy) MAHTTPCompletion completion;
@property (nonatomic, copy) MAHTTPChunk chunk;
@property (nonatomic, assign) CURL *handle;
- (void)startWithRequest:(NSURLRequest *)request;
@end

@implementation MAHTTPTask

- (void)startWithRequest:(NSURLRequest *)request {
	self.receivedData = [NSMutableData data];
	if (![request valueForHTTPHeaderField:@"User-Agent"].length) {
		NSMutableURLRequest *updated = [request mutableCopy];
		[updated setValue:@MA_DEFAULT_USER_AGENT forHTTPHeaderField:@"User-Agent"];
		request = updated;
	}
	if ([request.URL.scheme.lowercaseString isEqualToString:@"https"]) {
		static NSOperationQueue *queue;
		static dispatch_once_t once;
		dispatch_once(&once, ^{
			queue = [[NSOperationQueue alloc] init];
			queue.maxConcurrentOperationCount = 3;
		});
		NSURLRequest *snapshot = [request copy];
		[queue addOperationWithBlock:^{
			@autoreleasepool {
				if (!self.cancelled) [self performHTTPS:snapshot];
			}
		}];
		return;
	}
	self.connection = [[NSURLConnection alloc] initWithRequest:request delegate:self startImmediately:YES];
}

#pragma mark - NSURLConnectionDataDelegate

- (void)cancel {
	self.cancelled = YES;
	self.completion = nil;
	[self.connection cancel];
	self.connection = nil;
	[[MAHTTPClient activeTasks] removeObject:self];
}

- (NSURLRequest *)connection:(NSURLConnection *)connection willSendRequest:(NSURLRequest *)request
            redirectResponse:(NSURLResponse *)redirect {
	return self.restrictedRequest && redirect ? nil : request;
}

- (void)connection:(NSURLConnection *)connection didReceiveResponse:(NSURLResponse *)response {
	self.response = response;
	[self.receivedData setLength:0];
}

- (void)connection:(NSURLConnection *)connection didReceiveData:(NSData *)data {
	if ((self.restrictedRequest || self.chunk) && self.receivedData.length + data.length > 12 * 1024 * 1024) {
		MAHTTPCompletion handler = self.completion;
		[self cancel];
		if (handler) handler(self.response, nil, [NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorDataLengthExceedsMaximum userInfo:nil]);
		return;
	}
	[self.receivedData appendData:data];
	if (self.chunk && !self.cancelled && [self.response isKindOfClass:[NSHTTPURLResponse class]]) {
		NSInteger status = [(NSHTTPURLResponse *)self.response statusCode];
		if (status >= 200 && status < 300) self.chunk(data);
	}
}

- (NSCachedURLResponse *)connection:(NSURLConnection *)connection willCacheResponse:(NSCachedURLResponse *)cached {
	return self.restrictedRequest ? nil : cached;
}

- (void)connection:(NSURLConnection *)connection didFailWithError:(NSError *)error {
	if (self.completion) self.completion(self.response, self.receivedData, error);
	[[MAHTTPClient activeTasks] removeObject:self];
}

- (void)connectionDidFinishLoading:(NSURLConnection *)connection {
	if (self.completion) self.completion(self.response, self.receivedData, nil);
	[[MAHTTPClient activeTasks] removeObject:self];
}

#pragma mark - HTTPS

static int MACheckCancel(void *context, curl_off_t total, curl_off_t now, curl_off_t up, curl_off_t sent) {
	return [(__bridge MAHTTPTask *)context cancelled] ? 1 : 0;
}

static size_t MAReceive(char *bytes, size_t size, size_t count, void *context) {
	MAHTTPTask *task = (__bridge MAHTTPTask *)context;
	if (task.cancelled) return 0;
	NSUInteger limit = (task.restrictedRequest || task.chunk ? 12 : 48) * 1024 * 1024;
	if (size && count > (limit - task.receivedData.length) / size) {
		task.overflow = YES;
		return 0;
	}
	[task.receivedData appendBytes:bytes length:size * count];
	if (task.chunk && size && count) {
		long status = 0;
		curl_easy_getinfo(task.handle, CURLINFO_RESPONSE_CODE, &status);
		if (status >= 200 && status < 300) {
			// curl reuses its receive buffer. Deliver immutable copies in order.
			NSData *part = [[NSData alloc] initWithBytes:bytes length:size * count];
			dispatch_async(dispatch_get_main_queue(), ^{
				if (!task.cancelled) task.chunk(part);
			});
		}
	}
	return size * count;
}

- (NSError *)networkError:(CURLcode)code host:(NSString *)host {
	NSInteger urlCode = NSURLErrorCannotLoadFromNetwork;
	NSString *reason;
	switch (code) {
		case CURLE_PEER_FAILED_VERIFICATION:
		case CURLE_SSL_CACERT_BADFILE:
			urlCode = NSURLErrorServerCertificateUntrusted;
			reason = MALocalizedString(@"Не удалось проверить сертификат. Проверьте дату и время на устройстве.");
			break;
		case CURLE_SSL_CONNECT_ERROR:
			urlCode = NSURLErrorSecureConnectionFailed;
			reason = MALocalizedString(@"Не удалось установить соединение TLS. Проверьте доступ к серверу из другой сети.");
			break;
		case CURLE_OPERATION_TIMEDOUT: urlCode = NSURLErrorTimedOut; break;
		case CURLE_COULDNT_RESOLVE_HOST: urlCode = NSURLErrorCannotFindHost; break;
		case CURLE_COULDNT_CONNECT: urlCode = NSURLErrorCannotConnectToHost; break;
		case CURLE_RECV_ERROR:
		case CURLE_SEND_ERROR: urlCode = NSURLErrorNetworkConnectionLost; break;
		case CURLE_URL_MALFORMAT: urlCode = NSURLErrorBadURL; break;
		default: break;
	}
	if (self.overflow) urlCode = NSURLErrorDataLengthExceedsMaximum;
	if (!reason) reason = [[NSError errorWithDomain:NSURLErrorDomain code:urlCode userInfo:nil] localizedDescription];
	// Не включаем в сообщение полный URL, заголовки, ключи или тело запроса.
	NSString *text = [NSString stringWithFormat:@"%@ (curl %d)\n%@", host, (int)code, reason];
	return [NSError errorWithDomain:NSURLErrorDomain code:urlCode userInfo:@{NSLocalizedDescriptionKey:text}];
}

- (CURLcode)transfer:(NSURLRequest *)request handle:(CURL *)curl headers:(struct curl_slist *)headers {
	NSString *bundle = [[NSBundle mainBundle] pathForResource:@"cacert" ofType:@"pem"];
	BOOL post = [request.HTTPMethod isEqualToString:@"POST"];
	BOOL imageDownload = !self.restrictedRequest && !post && !headers;
	CURLcode code = MAConfigureHTTPS(curl, request.URL.absoluteString.UTF8String, bundle.fileSystemRepresentation,
	                                (long)ceil(request.timeoutInterval), imageDownload,
	                                [request valueForHTTPHeaderField:@"User-Agent"].UTF8String);
	if (code != CURLE_OK) return code;
#define MA_OPTION(option, value) do { \
	code = curl_easy_setopt(curl, option, value); \
	if (code != CURLE_OK) return code; \
} while (0)
	MA_OPTION(CURLOPT_HTTPHEADER, headers);
	MA_OPTION(CURLOPT_WRITEFUNCTION, MAReceive);
	MA_OPTION(CURLOPT_WRITEDATA, (__bridge void *)self);
	MA_OPTION(CURLOPT_XFERINFOFUNCTION, MACheckCancel);
	MA_OPTION(CURLOPT_XFERINFODATA, (__bridge void *)self);
	MA_OPTION(CURLOPT_NOPROGRESS, 0L);
	// CURLOPT_POSTFIELDS хранит указатель до завершения curl_easy_perform.
	__attribute__((objc_precise_lifetime)) NSData *body = request.HTTPBody;
	if (post) {
		MA_OPTION(CURLOPT_POSTFIELDSIZE_LARGE, (curl_off_t)body.length);
		MA_OPTION(CURLOPT_POSTFIELDS, body.length ? (const char *)body.bytes : "");
	} else if (![request.HTTPMethod isEqualToString:@"GET"]) {
		return CURLE_UNSUPPORTED_PROTOCOL;
	}
#undef MA_OPTION
	self.handle = curl;
	code = curl_easy_perform(curl);
	self.handle = NULL;
	return code;
}

- (void)performHTTPS:(NSURLRequest *)request {
	static dispatch_once_t once;
	static CURLcode initResult;
	dispatch_once(&once, ^{ initResult = curl_global_init(CURL_GLOBAL_DEFAULT); });
	CURL *curl = initResult == CURLE_OK ? curl_easy_init() : NULL;
	CURLcode code = curl ? CURLE_OK : CURLE_FAILED_INIT;
	struct curl_slist *headers = NULL;
	NSDictionary *fields = request.allHTTPHeaderFields;
	for (NSString *key in fields) {
		NSString *line = [NSString stringWithFormat:@"%@: %@", key, fields[key]];
		if ([line rangeOfCharacterFromSet:[NSCharacterSet newlineCharacterSet]].location != NSNotFound) {
			code = CURLE_BAD_FUNCTION_ARGUMENT;
			break;
		}
		// curl добавляет User-Agent отдельно. Он не мешает редиректам загрузки изображений.
		if ([key caseInsensitiveCompare:@"User-Agent"] == NSOrderedSame) continue;
		struct curl_slist *next = curl_slist_append(headers, line.UTF8String);
		if (!next) { code = CURLE_OUT_OF_MEMORY; break; }
		headers = next;
	}
	if (!code && !self.cancelled) code = [self transfer:request handle:curl headers:headers];
	if (!code && !self.cancelled) {
		long status = 0;
		char *type = NULL;
		curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &status);
		curl_easy_getinfo(curl, CURLINFO_CONTENT_TYPE, &type);
		NSString *mime = type ? [NSString stringWithUTF8String:type] : nil;
		self.response = [[NSHTTPURLResponse alloc] initWithURL:request.URL statusCode:status HTTPVersion:@"HTTP/1.1"
			headerFields:mime ? @{@"Content-Type":mime} : @{}];
	}
	if (curl) curl_easy_cleanup(curl);
	curl_slist_free_all(headers);
	dispatch_async(dispatch_get_main_queue(), ^{
		MAHTTPCompletion handler = self.completion;
		self.completion = nil;
		[[MAHTTPClient activeTasks] removeObject:self];
		if (!self.cancelled && handler) {
			NSError *error = code ? [self networkError:code host:request.URL.host] : nil;
			handler(self.response, error ? nil : self.receivedData, error);
		}
	});
}

@end

@implementation MAHTTPClient

+ (NSMutableSet *)activeTasks {
	static NSMutableSet *tasks = nil;
	static dispatch_once_t onceToken;
	dispatch_once(&onceToken, ^{
		tasks = [NSMutableSet set];
	});
	return tasks;
}

+ (void)sendAsynchronousRequest:(NSURLRequest *)request completion:(MAHTTPCompletion)completion {
	[self sendRequest:request chunk:nil completion:completion];
}

+ (id<MACancellableRequest>)sendRequest:(NSURLRequest *)request chunk:(MAHTTPChunk)chunk completion:(MAHTTPCompletion)completion {
	MAHTTPTask *task = [[MAHTTPTask alloc] init];
	task.chunk = chunk;
	task.completion = completion;
	[[self activeTasks] addObject:task];
	[task startWithRequest:request];
	return task;
}

+ (id<MACancellableRequest>)sendRestrictedRequest:(NSURLRequest *)request completion:(MAHTTPCompletion)completion {
	MAHTTPTask *task = [[MAHTTPTask alloc] init];
	task.restrictedRequest = YES;
	task.completion = completion;
	[[self activeTasks] addObject:task];
	[task startWithRequest:request];
	return task;
}

+ (id<MACancellableRequest>)loadPreview:(NSURL *)url completion:(MAHTTPCompletion)completion {
	if (![url.scheme.lowercaseString isEqualToString:@"https"] || !url.host.length || url.user || url.password) {
		if (completion) completion(nil, nil, [NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorBadURL userInfo:nil]);
		return nil;
	}
	NSURLRequest *request = [NSURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:25];
	return [self sendRestrictedRequest:request completion:completion];
}

+ (id<MACancellableRequest>)sendVoiceRequest:(NSURLRequest *)request completion:(MAHTTPCompletion)completion {
	// Локальный сервер без ключа может работать по HTTP. Секреты передаём только по HTTPS.
	BOOL hasKey = [request valueForHTTPHeaderField:@"Authorization"].length ||
		[request valueForHTTPHeaderField:@"xi-api-key"].length || [request valueForHTTPHeaderField:@"x-api-key"].length;
	if (hasKey && ![request.URL.scheme.lowercaseString isEqualToString:@"https"]) {
		if (completion) completion(nil, nil, [NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorBadURL userInfo:nil]);
		return nil;
	}
	return [self sendRestrictedRequest:request completion:completion];
}

@end
