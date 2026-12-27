#import "CBMobileSubtitles.h"
#import <AVFoundation/AVFoundation.h>
#import <CBWhisper/whisper.h>
#include <algorithm>
#include <atomic>
#include <cmath>
#include <vector>

static FlutterError *failure(NSString *reason) {
    return [FlutterError errorWithCode:@"subtitle" message:reason details:nil];
}

@interface CBSubtitleSession : NSObject {
@public
    struct whisper_context *model;
    std::atomic<bool> cancelled;
}
@end

@implementation CBSubtitleSession
- (instancetype)init {
    if ((self = [super init])) cancelled.store(false);
    return self;
}

- (void)dealloc {
    if (model) whisper_free(model);
}

- (id)transcribe:(NSDictionary *)args {
    NSString *path = args[@"source"];
    int start = [args[@"start_ms"] intValue];
    int length = [args[@"duration_ms"] intValue];
    NSUInteger index = [args[@"audio_track"] unsignedIntegerValue];
    if (!model || !path.isAbsolutePath || start < 0 || length <= 0 || length > 30000)
        return failure(@"Invalid local subtitle request");
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:[NSURL fileURLWithPath:path] options:nil];
    NSArray *tracks = [asset tracksWithMediaType:AVMediaTypeAudio];
    if (index >= tracks.count) return failure(@"Audio track unavailable");
    NSError *error = nil;
    AVAssetReader *reader = [[AVAssetReader alloc] initWithAsset:asset error:&error];
    if (!reader) return failure(error.localizedDescription);
    reader.timeRange = CMTimeRangeMake(CMTimeMake(start, 1000), CMTimeMake(length, 1000));
    NSDictionary *settings = @{
        AVFormatIDKey: @(kAudioFormatLinearPCM), AVSampleRateKey: @16000,
        AVNumberOfChannelsKey: @1, AVLinearPCMBitDepthKey: @32,
        AVLinearPCMIsFloatKey: @YES, AVLinearPCMIsBigEndianKey: @NO,
        AVLinearPCMIsNonInterleaved: @NO
    };
    AVAssetReaderTrackOutput *output =
        [AVAssetReaderTrackOutput assetReaderTrackOutputWithTrack:tracks[index] outputSettings:settings];
    if (![reader canAddOutput:output]) return failure(@"Unsupported audio format");
    [reader addOutput:output];
    if (![reader startReading]) return failure(reader.error.localizedDescription);

    std::vector<float> pcm(length * 16);
    while (!cancelled.load()) {
        CMSampleBufferRef sample = [output copyNextSampleBuffer];
        if (!sample) break;
        auto block = CMSampleBufferGetDataBuffer(sample);
        auto time = CMSampleBufferGetPresentationTimeStamp(sample);
        if (!block || !CMTIME_IS_NUMERIC(time)) {
            CFRelease(sample);
            return failure(@"Invalid audio buffer");
        }
        const auto first = CMTimeConvertScale(time, 16000, kCMTimeRoundingMethod_Default).value
                         - (int64_t)start * 16;
        const auto skip = std::max<int64_t>(0, -first);
        const auto offset = std::max<int64_t>(0, first);
        const auto count = std::min<int64_t>(CMSampleBufferGetNumSamples(sample) - skip,
                                              (int64_t)pcm.size() - offset);
        OSStatus status = 0;
        if (count > 0) status = CMBlockBufferCopyDataBytes(block, skip * sizeof(float),
                                                            count * sizeof(float), pcm.data() + offset);
        CFRelease(sample);
        if (status) return failure(@"Failed to read audio samples");
    }
    if (cancelled.load()) return failure(@"Cancelled");
    if (reader.status == AVAssetReaderStatusFailed) return failure(reader.error.localizedDescription);
    if (std::none_of(pcm.begin(), pcm.end(), [](float x){ return std::abs(x) > 0.002f; }))
        return @{@"segments": @[]};

    auto params = whisper_full_default_params(WHISPER_SAMPLING_GREEDY);
    params.n_threads = 3;
    params.no_context = true;
    params.no_timestamps = false;
    params.print_progress = params.print_realtime = params.print_timestamps = false;
    params.language = [args[@"language"] UTF8String];
    params.translate = [args[@"translate"] boolValue];
    params.abort_callback_user_data = &cancelled;
    params.abort_callback = [](void *flag) { return static_cast<std::atomic<bool> *>(flag)->load(); };
    if (whisper_full(model, params, pcm.data(), (int)pcm.size()) || cancelled.load())
        return failure(@"Whisper failed or cancelled");
    NSMutableArray *segments = [NSMutableArray array];
    for (int i = 0; i < whisper_full_n_segments(model); i++) {
        NSString *text = [NSString stringWithUTF8String:whisper_full_get_segment_text(model, i)];
        [segments addObject:@{@"text": text ?: @"",
            @"start_ms": @(start + 10 * whisper_full_get_segment_t0(model, i)),
            @"end_ms": @(start + 10 * whisper_full_get_segment_t1(model, i))}];
    }
    return @{@"segments": segments,
             @"language": [NSString stringWithUTF8String:whisper_lang_str(whisper_full_lang_id(model))]};
}
@end

@implementation CBMobileSubtitles {
    dispatch_queue_t _worker;
    NSMutableDictionary<NSString *, CBSubtitleSession *> *_sessions;
}

+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar> *)registrar {
    FlutterMethodChannel *channel = [FlutterMethodChannel
        methodChannelWithName:@"cb_file_manager/mobile_subtitles" binaryMessenger:registrar.messenger];
    CBMobileSubtitles *plugin = [CBMobileSubtitles new];
    plugin->_worker = dispatch_queue_create("com.cbv.filehub.subtitles", DISPATCH_QUEUE_SERIAL);
    plugin->_sessions = [NSMutableDictionary dictionary];
    [registrar addMethodCallDelegate:plugin channel:channel];
}

- (void)handleMethodCall:(FlutterMethodCall *)call result:(FlutterResult)result {
    NSDictionary *args = call.arguments;
    NSString *key = args[@"id"];
    BOOL opening = [call.method isEqualToString:@"open"];
    BOOL closing = [call.method isEqualToString:@"close"];
    CBSubtitleSession *session = _sessions[key];
    if (opening) {
        session = [CBSubtitleSession new];
        _sessions[key] = session;
    } else if (closing) {
        if (!session) { result(nil); return; }
        session->cancelled.store(true);
        [_sessions removeObjectForKey:key];
    } else if (!session || ![call.method isEqualToString:@"transcribe"]) {
        result(failure(@"Unknown subtitle request"));
        return;
    }
    dispatch_async(_worker, ^{
        @autoreleasepool {
            id response = nil;
            if (closing) {
                if (session->model) whisper_free(session->model);
                session->model = nullptr;
            } else if (session->cancelled.load()) {
                response = failure(@"Cancelled");
            } else if (opening) {
                auto params = whisper_context_default_params();
                params.use_gpu = false;
                session->model = whisper_init_from_file_with_params([args[@"model"] fileSystemRepresentation], params);
                if (!session->model) response = failure(@"Unable to load Whisper model");
            } else {
                response = [session transcribe:args];
            }
            dispatch_async(dispatch_get_main_queue(), ^{ result(response); });
        }
    });
}
@end
