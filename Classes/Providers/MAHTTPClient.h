#import <Foundation/Foundation.h>

typedef void (^MAHTTPCompletion)(NSURLResponse *response, NSData *data, NSError *error);
typedef void (^MAHTTPChunk)(NSData *data);

@protocol MACancellableRequest <NSObject>
- (void)cancel;
@end

// HTTPS использует libcurl с Mbed TLS и проверкой имени и цепочки сертификатов.
// Локальные HTTP-серверы остаются на NSURLConnection.
@interface MAHTTPClient : NSObject

+ (void)sendAsynchronousRequest:(NSURLRequest *)request completion:(MAHTTPCompletion)completion;

// Chunks of successful responses arrive on the main queue before completion.
+ (id<MACancellableRequest>)sendRequest:(NSURLRequest *)request chunk:(MAHTTPChunk)chunk completion:(MAHTTPCompletion)completion;

// Только HTTPS, без заголовков провайдера и переходов на другие адреса.
+ (id<MACancellableRequest>)loadPreview:(NSURL *)url completion:(MAHTTPCompletion)completion;

// Без переадресации записи на другой сервер.
+ (id<MACancellableRequest>)sendVoiceRequest:(NSURLRequest *)request completion:(MAHTTPCompletion)completion;

@end
