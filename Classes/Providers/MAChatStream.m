#import "MAChatStream.h"
#import "MAEventStream.h"
#import "MALocalization.h"

static NSString *const MAStreamDisabled = @"MAChatStreamingDisabled";

@interface MAChatStream () {
	MAEventStream _reader;
	NSMutableString *_answer;
	MAProviderProgress _progress;
	MAProviderCompletion _completion;
	__weak id<MACancellableRequest> _task;
	NSTimeInterval _lastUpdate;
	NSUInteger _published;
	BOOL _finished, _sawFinish, _plainJSON, _classified, _scheduled;
	NSError *_error;
}
@end

@implementation MAChatStream

+ (BOOL)enabled {
	return ![[NSUserDefaults standardUserDefaults] boolForKey:MAStreamDisabled];
}

+ (void)setEnabled:(BOOL)enabled {
	[[NSUserDefaults standardUserDefaults] setBool:!enabled forKey:MAStreamDisabled];
}

- (void)dealloc {
	MAEventFree(&_reader);
}

- (void)fail:(NSString *)message {
	_error = [NSError errorWithDomain:MAProviderErrorDomain code:MAProviderErrorBadResponse
		userInfo:@{NSLocalizedDescriptionKey:message ?: MALocalizedString(@"Не удалось разобрать ответ сервера")}];
}

- (void)appendContent:(id)content {
	if ([content isKindOfClass:[NSString class]]) [_answer appendString:content];
	else if ([content isKindOfClass:[NSArray class]]) {
		for (id part in content) {
			if ([part isKindOfClass:[NSDictionary class]] && [part[@"type"] isEqual:@"text"] &&
			    [part[@"text"] isKindOfClass:[NSString class]]) [_answer appendString:part[@"text"]];
		}
	}
}

// Return YES only at a terminal event. Ignore metadata, pings, thinking and tool deltas.
- (BOOL)event:(NSData *)data {
	if (!data.length) return NO;
	if (data.length == 6 && !memcmp(data.bytes, "[DONE]", 6)) return YES;
	id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
	if (![json isKindOfClass:[NSDictionary class]]) {
		[self fail:nil];
		return YES;
	}
	id type = json[@"type"];
	id error = json[@"error"];
	if ((error && error != [NSNull null]) || [type isEqual:@"error"]) {
		id message = [error isKindOfClass:[NSDictionary class]] ? error[@"message"] : error;
		[self fail:[message isKindOfClass:[NSString class]] ? message : nil];
		return YES;
	}
	if ([type isEqual:@"message_stop"]) return YES;
	if ([type isEqual:@"content_block_start"] || [type isEqual:@"content_block_delta"]) {
		id part = [type isEqual:@"content_block_start"] ? json[@"content_block"] : json[@"delta"];
		if ([part isKindOfClass:[NSDictionary class]] &&
		    ([part[@"type"] isEqual:@"text_delta"] || [part[@"type"] isEqual:@"text"]))
			[self appendContent:part[@"text"]];
		return NO;
	}
	id choices = json[@"choices"];
	if (![choices isKindOfClass:[NSArray class]]) return NO;
	for (id choice in choices) {
		if (![choice isKindOfClass:[NSDictionary class]]) continue;
		if (choice[@"index"] && ![choice[@"index"] isEqual:@0]) continue;
		id part = choice[@"delta"];
		if (!part && !_answer.length) part = choice[@"message"];
		if ([part isKindOfClass:[NSDictionary class]]) [self appendContent:part[@"content"]];
		else [self appendContent:choice[@"text"]];
		id reason = choice[@"finish_reason"];
		if ([reason isKindOfClass:[NSString class]] && [reason length]) _sawFinish = YES;
		break;
	}
	return NO;
}

static int MAChatEvent(const char *bytes, size_t length, void *context) {
	@autoreleasepool {
		NSData *event = [NSData dataWithBytesNoCopy:(void *)bytes length:length freeWhenDone:NO];
		return [(__bridge MAChatStream *)context event:event];
	}
}

- (void)publish:(BOOL)force {
	if (_published == _answer.length) return;
	NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
	// Reflow Markdown at most ten times a second; long answers cost more on armv7.
	NSTimeInterval remaining = (_answer.length > 4096 ? .25 : .10) - (now - _lastUpdate);
	if (!force && _published && remaining > 0) {
		if (!_scheduled) {
			_scheduled = YES;
			__weak MAChatStream *weak = self;
			dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(MIN(remaining,.25) * NSEC_PER_SEC)),
				dispatch_get_main_queue(), ^{
					MAChatStream *stream = weak;
					if (!stream || stream->_finished) return;
					stream->_scheduled = NO;
					[stream publish:YES];
				});
		}
		return;
	}
	_lastUpdate = now;
	_published = _answer.length;
	_progress([_answer copy]);
}

- (void)finish {
	if (_finished) return;
	_finished = YES;
	if (!_answer.length && !_error) [self fail:nil];
	if (_error) [self publish:YES];
	_completion(_error ? nil : [_answer copy], _error);
}

- (void)receive:(NSData *)data {
	if (_finished || _plainJSON || !data.length) return;
	if (!_classified) {
		const unsigned char *bytes = data.bytes;
		for (NSUInteger i = 0; i < data.length; i++) {
			if (bytes[i] <= ' ') continue;
			_classified = YES;
			_plainJSON = bytes[i] == '{' || bytes[i] == '[';
			break;
		}
		if (_plainJSON) return;
	}
	int result = MAEventFeed(&_reader, data.bytes, data.length, MAChatEvent, (__bridge void *)self);
	if (result) {
		if (result < 0) [self fail:nil];
		// A server may leave the connection open after its terminal event.
		[_task cancel];
		[self finish];
	} else [self publish:NO];
}

+ (id<MACancellableRequest>)send:(NSMutableURLRequest *)request
                        progress:(MAProviderProgress)progress
                      completion:(MAProviderCompletion)completion
                        fallback:(MAHTTPCompletion)fallback {
	if (!progress) return [MAHTTPClient sendRequest:request chunk:nil completion:fallback];
	[request setValue:@"text/event-stream, application/json" forHTTPHeaderField:@"Accept"];
	if (request.timeoutInterval < 300) request.timeoutInterval = 300;
	MAChatStream *stream = [[self alloc] init];
	stream->_answer = [NSMutableString string];
	stream->_progress = [progress copy];
	stream->_completion = [completion copy];
	id<MACancellableRequest> task = [MAHTTPClient sendRequest:request chunk:^(NSData *data) {
		[stream receive:data];
	} completion:^(NSURLResponse *response, NSData *data, NSError *error) {
		if (stream->_finished) return;
		int terminal = 0;
		if (!error && !stream->_plainJSON)
			terminal = MAEventFeed(&stream->_reader, NULL, 0, MAChatEvent, (__bridge void *)stream);
		// Preserve ordinary JSON responses and existing HTTP error parsing without a second POST.
		if (!stream->_reader.events) {
			stream->_finished = YES;
			fallback(response, data, error);
			return;
		}
		if (error) stream->_error = error;
		else if (!terminal && !stream->_sawFinish) [stream fail:MALocalizedString(@"Поток ответа прерван")];
		[stream finish];
	}];
	stream->_task = task;
	return task;
}
@end
