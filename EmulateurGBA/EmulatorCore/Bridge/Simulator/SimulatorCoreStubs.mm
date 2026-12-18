//
//  SimulatorCoreStubs.mm
//  EmulateurGBA
//
//  SIMULATOR BUILD ONLY. Stand-ins for the seven cores that exist only as
//  device-only static libraries, so the app builds and runs in the iOS
//  Simulator (decided 2026-11-14 for the iPhone Duo, which can only be tested
//  in Xcode's simulator: no Duo is available to test on).
//
//  HOW IT IS KEPT OFF THE DEVICE. The project excludes this file from every
//  `iphoneos` build (`EXCLUDED_SOURCE_FILE_NAMES[sdk=iphoneos*]`), and excludes
//  the real bridges, the core libraries, MoltenVK, `GameArchiveReader.c` and
//  `RADiscFileReader.c` from every `iphonesimulator` build. The body is also
//  wrapped in `TARGET_OS_SIMULATOR`, so even a wrong project setting cannot
//  put a fake core in a device binary: the classes would then be missing and
//  the device link would fail loudly, never ship quietly.
//
//  WHAT IT IS FOR. Layout, every page and sheet, the game page in every pose:
//  each class keeps the real class's name, its screen size, display shape,
//  frame rate and pixel order (copied from the real `.mm`, file and line in
//  each comment), so the game page lays out exactly as with the real core. The
//  picture is a moving test pattern, never a game. GBA, Game Boy and Game Boy
//  Color are NOT stubbed: mGBA compiles from source in this target and runs
//  for real in the simulator.
//
//  WHAT IT IS NOT. Saves, states, rewind, cheats, achievements, archives and
//  `.chd` discs all refuse (return NO / 0 / unsupported), so nothing written in
//  the simulator can look like a real save. A simulator run proves layout and
//  flow, never emulation.
//
#import <TargetConditionals.h>

#if TARGET_OS_SIMULATOR

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <stdio.h>
#import <stdlib.h>
#import <string.h>
#import <strings.h>
#import <vector>

#import "../MelonDSBridge.h"
#import "../MesenBridge.h"
#import "../PCSXBridge.h"
#import "../N64Bridge.h"
#import "../BlastEmBridge.h"
#import "../PSPBridge.h"
#import "../CTRBridge.h"
#import "../../../Data/FileStorage/GameArchiveReader.h"
#import "../../../Data/RetroAchievements/RADiscFileReader.h"

// MARK: - Constants the Swift side reads (values from the real bridges)

const NSInteger NDSScreenWidth = 256;                       // MelonDSBridge.mm:29
const NSInteger NDSScreenHeight = 192;                      // MelonDSBridge.mm:30
const NSInteger SNESBufferWidth  = 512;                     // MesenBridge.mm:179
const NSInteger SNESBufferHeight = 448;                     // MesenBridge.mm:180
const NSInteger NESBufferWidth   = 256 - 8;                 // MesenBridge.mm:181 (kNesOverscanLeft 8)
const NSInteger NESBufferHeight  = 240;                     // MesenBridge.mm:182
const NSInteger SMSBufferWidth   = 256;                     // MesenBridge.mm:183
const NSInteger SMSBufferHeight  = 240 - 2 * 24;            // MesenBridge.mm:184 (kSmsOverscanTopBottom 24)
const NSInteger GGBufferWidth    = 256 - 2 * 48;            // MesenBridge.mm:185 (kGgOverscan 48)
const NSInteger GGBufferHeight   = 240 - 2 * 48;            // MesenBridge.mm:186
const NSInteger PS1MaxBufferWidth  = 1024;                  // PCSXBridge.mm:74
const NSInteger PS1MaxBufferHeight = 512;                   // PCSXBridge.mm:75
const NSInteger N64MaxBufferWidth  = 640;                   // N64Bridge.mm:94
const NSInteger N64MaxBufferHeight = 576;                   // N64Bridge.mm:95
const NSInteger MDMaxBufferWidth  = 320;                    // BlastEmBridge.mm:62
const NSInteger MDMaxBufferHeight = 480;                    // BlastEmBridge.mm:63
const NSInteger PSPMaxBufferWidth  = 480;                   // PSPBridge.mm:73
const NSInteger PSPMaxBufferHeight = 272;                   // PSPBridge.mm:74
const NSInteger CTRPictureWidth  = 400;                     // CTRBridge.mm:77
const NSInteger CTRPictureHeight = 480;                     // CTRBridge.mm:78
const CGRect CTRBottomScreenRect = { { 40, 240 }, { 320, 240 } };  // CTRBridge.mm:79

NSNotificationName const N64BridgeDisplayLostNotification = @"N64BridgeDisplayLostNotification";
NSNotificationName const PSPBridgeDisplayLostNotification = @"PSPBridgeDisplayLostNotification";
NSNotificationName const PSPBridgeBootFailedNotification = @"PSPBridgeBootFailedNotification";
NSNotificationName const PSPBridgeGameHaltedNotification = @"PSPBridgeGameHaltedNotification";
NSNotificationName const CTRBridgeDisplayLostNotification = @"CTRBridgeDisplayLostNotification";
NSNotificationName const CTRBridgeGameEndedNotification = @"CTRBridgeGameEndedNotification";

// MARK: - The shared stand-in

/// One fake console: a buffer of the real size, filled each frame with moving
/// colour bars so a frozen picture is visible at a glance. Subclasses only set
/// the shape (`configure...`) and add their console's extra methods.
@interface SimStubCore : NSObject <EmulatorBridge> {
@protected
    std::vector<uint32_t> _pixels;
    NSInteger _width, _height, _stride, _maxHeight;
    CGFloat _aspect;
    double _fps;
    unsigned int _sampleRate;
    BOOL _bgra, _touch, _loaded;
    uint32_t _frame;
}
- (void)configureWidth:(NSInteger)w height:(NSInteger)h stride:(NSInteger)stride
             maxHeight:(NSInteger)maxH aspect:(CGFloat)aspect fps:(double)fps
            sampleRate:(unsigned int)rate bgra:(BOOL)bgra touch:(BOOL)touch;
@end

@implementation SimStubCore

- (void)configureWidth:(NSInteger)w height:(NSInteger)h stride:(NSInteger)stride
             maxHeight:(NSInteger)maxH aspect:(CGFloat)aspect fps:(double)fps
            sampleRate:(unsigned int)rate bgra:(BOOL)bgra touch:(BOOL)touch {
    _width = w; _height = h; _stride = stride; _maxHeight = maxH;
    _aspect = aspect; _fps = fps; _sampleRate = rate; _bgra = bgra; _touch = touch;
    _pixels.assign((size_t)(stride * maxH), 0xFF000000u);
}

- (BOOL)isROMLoaded { return _loaded; }
- (NSInteger)screenWidth { return _width; }
- (NSInteger)screenHeight { return _height; }
- (NSInteger)bufferStride { return _stride; }
- (NSInteger)totalBufferHeight { return _height; }
- (NSInteger)maxBufferHeight { return _maxHeight; }
- (BOOL)hasTouchScreen { return _touch; }
- (CGFloat)displayAspect { return _aspect; }
- (BOOL)usesBGRAPixelOrder { return _bgra; }
- (double)framesPerSecond { return _fps; }

- (BOOL)loadROMAtPath:(NSString *)path { (void)path; _loaded = YES; _frame = 0; return YES; }
- (void)reset { _frame = 0; }
- (void)setSavePath:(NSString *)path { (void)path; }
- (void)flushSaveData {}

/// Eight vertical bars that scroll one pixel a frame, then a white band that
/// marks the top edge (so a picture drawn upside down is obvious).
- (void)runFrame {
    if (!_loaded) return;
    static const uint32_t bars[8] = {
        0xFFFFFFFFu, 0xFF00FFFFu, 0xFFFFFF00u, 0xFF00FF00u,
        0xFFFF00FFu, 0xFF0000FFu, 0xFFFF0000u, 0xFF000000u,
    };
    const NSInteger rows = MIN(_height, _maxHeight);
    for (NSInteger y = 0; y < rows; y++) {
        uint32_t *row = _pixels.data() + y * _stride;
        for (NSInteger x = 0; x < _width; x++) {
            row[x] = (y < 6) ? 0xFFFFFFFFu : bars[((x + (NSInteger)_frame) * 8 / MAX(_width, 1)) & 7];
        }
    }
    _frame++;
}

- (void)setKeys:(uint32_t)keys { (void)keys; }
- (void)setGBPalette:(const uint32_t *)colors { (void)colors; }
- (BOOL)isDMGPaletteApplicable { return NO; }
- (const uint32_t *)frameBuffer { return _loaded ? _pixels.data() : NULL; }

- (CGImageRef)createFrameImage {
    if (!_loaded || _width <= 0 || _height <= 0) return NULL;
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    // Both pixel orders hold an opaque colour per pixel; the test pattern is
    // symmetric enough that the byte order only swaps two bar colours.
    CGContextRef ctx = CGBitmapContextCreate(_pixels.data(), (size_t)_width, (size_t)_height, 8,
                                             (size_t)_stride * sizeof(uint32_t), space,
                                             kCGBitmapByteOrder32Little | kCGImageAlphaNoneSkipFirst);
    CGColorSpaceRelease(space);
    if (!ctx) return NULL;
    CGImageRef image = CGBitmapContextCreateImage(ctx);
    CGContextRelease(ctx);
    return image;
}
- (CGImageRef)createDualScreenFrameImage { return NULL; }

- (BOOL)saveStateToPath:(NSString *)path { (void)path; return NO; }
- (BOOL)loadStateFromPath:(NSString *)path { (void)path; return NO; }
- (NSInteger)readMemoryAtAddress:(uint32_t)address into:(uint8_t *)buffer length:(NSInteger)length {
    (void)address; (void)buffer; (void)length; return 0;
}
- (void)setSpeedMultiplier:(int)multiplier { (void)multiplier; }
- (unsigned int)audioSampleRate { return _sampleRate; }
- (NSInteger)readAudioSamples:(int16_t *)buffer count:(NSInteger)count { (void)buffer; (void)count; return 0; }
- (unsigned int)consumePendingAudioRate { return 0; }
- (void)initRewind:(NSInteger)seconds { (void)seconds; }
- (void)rewindAppend {}
- (BOOL)rewindFrames:(NSInteger)count { (void)count; return NO; }
- (void)shutdown { _loaded = NO; }
- (BOOL)addCheatCode:(NSString *)code type:(int)type { (void)code; (void)type; return NO; }
- (void)clearCheats {}
- (void)touchScreenAtX:(int)x y:(int)y { (void)x; (void)y; }
- (void)touchScreenRelease {}

@end

// MARK: - Nintendo DS (MelonDSBridge.mm:145-193)

@implementation MelonDSBridge { SimStubCore *_core; }
// The real class is not a SimStubCore subclass (its header declares NSObject),
// so each stand-in holds one and calls it. Every method is written out: no
// message forwarding, so `respondsToSelector:` (what Swift's optional protocol
// calls ask) answers exactly as for the real class.
- (instancetype)init {
    if ((self = [super init])) {
        _core = [SimStubCore new];
        [_core configureWidth:NDSScreenWidth height:NDSScreenHeight * 2 stride:NDSScreenWidth
                    maxHeight:NDSScreenHeight * 2
                       aspect:(CGFloat)NDSScreenWidth / (CGFloat)(NDSScreenHeight * 2)
                          fps:33513982.0 / 560190.0 sampleRate:48000 bgra:YES touch:YES];
    }
    return self;
}
// The DS's screen height is ONE screen (MelonDSBridge.mm:149), the buffer two.
- (NSInteger)screenWidth { return NDSScreenWidth; }
- (NSInteger)screenHeight { return NDSScreenHeight; }
- (BOOL)isROMLoaded { return _core.isROMLoaded; }
- (NSInteger)bufferStride { return NDSScreenWidth; }
- (NSInteger)totalBufferHeight { return NDSScreenHeight * 2; }
- (NSInteger)maxBufferHeight { return NDSScreenHeight * 2; }
- (BOOL)hasTouchScreen { return YES; }
- (CGFloat)displayAspect { return (CGFloat)NDSScreenWidth / (CGFloat)(NDSScreenHeight * 2); }
- (BOOL)usesBGRAPixelOrder { return YES; }
- (double)framesPerSecond { return 33513982.0 / 560190.0; }
- (BOOL)loadROMAtPath:(NSString *)path { return [_core loadROMAtPath:path]; }
- (void)reset { [_core reset]; }
- (void)setSavePath:(NSString *)path { [_core setSavePath:path]; }
- (void)flushSaveData {}
- (void)runFrame { [_core runFrame]; }
- (void)setKeys:(uint32_t)keys { (void)keys; }
- (void)setGBPalette:(const uint32_t *)colors { (void)colors; }
- (BOOL)isDMGPaletteApplicable { return NO; }
- (const uint32_t *)frameBuffer { return [_core frameBuffer]; }
- (CGImageRef)createFrameImage { return [_core createFrameImage]; }
- (CGImageRef)createDualScreenFrameImage { return [_core createFrameImage]; }
- (BOOL)saveStateToPath:(NSString *)path { (void)path; return NO; }
- (BOOL)loadStateFromPath:(NSString *)path { (void)path; return NO; }
- (NSInteger)readMemoryAtAddress:(uint32_t)a into:(uint8_t *)b length:(NSInteger)l { (void)a; (void)b; (void)l; return 0; }
- (void)setSpeedMultiplier:(int)m { (void)m; }
- (unsigned int)audioSampleRate { return 48000; }
- (NSInteger)readAudioSamples:(int16_t *)b count:(NSInteger)c { (void)b; (void)c; return 0; }
- (unsigned int)consumePendingAudioRate { return 0; }
- (void)initRewind:(NSInteger)s { (void)s; }
- (void)rewindAppend {}
- (BOOL)rewindFrames:(NSInteger)c { (void)c; return NO; }
- (void)shutdown { [_core shutdown]; }
- (BOOL)addCheatCode:(NSString *)code type:(int)type { (void)code; (void)type; return NO; }
- (void)clearCheats {}
- (void)touchScreenAtX:(int)x y:(int)y { (void)x; (void)y; }
- (void)touchScreenRelease {}
// Its own methods (MelonDSBridge.h).
- (void)setNDSLanguage:(int)language { (void)language; }
/// Same mapping as `resolveNDSLanguageFromLocale` (MelonDSBridge.mm:57-67):
/// Game Details shows it as the language "Auto" resolves to.
+ (int)autoResolvedNDSLanguageIndex {
    NSString *code = [[NSLocale currentLocale] languageCode];
    NSArray<NSString *> *order = @[@"ja", @"en", @"fr", @"de", @"it", @"es", @"zh"];
    NSUInteger i = code ? [order indexOfObject:code] : NSNotFound;
    return i == NSNotFound ? 1 : (int)i;
}
- (void)seedRealTimeClock {}
- (void)setMicBlowActive:(BOOL)active { (void)active; }
- (void)setLidClosed:(BOOL)closed { (void)closed; }
- (void)configureGBASlotROMPath:(NSString *)romPath savePath:(NSString *)savePath { (void)romPath; (void)savePath; }
@end

// MARK: - The six single-screen cores
//
// Each holds a SimStubCore configured with its console's real values. The
// macro writes the shared methods once (every one except loadROMAtPath:, which
// SIM_DEFAULT_LOAD adds, so the Mesen stand-in can write its own); each class then adds only its
// own extra methods. Written out per class (not a shared superclass) because
// every header declares `: NSObject <EmulatorBridge>` and must stay as it is.

#define SIM_FORWARDING_BRIDGE_BODY                                                                  \
- (BOOL)isROMLoaded { return _core.isROMLoaded; }                                                    \
- (NSInteger)screenWidth { return _core.screenWidth; }                                               \
- (NSInteger)screenHeight { return _core.screenHeight; }                                             \
- (NSInteger)bufferStride { return _core.bufferStride; }                                             \
- (NSInteger)totalBufferHeight { return _core.totalBufferHeight; }                                   \
- (NSInteger)maxBufferHeight { return _core.maxBufferHeight; }                                       \
- (BOOL)hasTouchScreen { return NO; }                                                                \
- (CGFloat)displayAspect { return _core.displayAspect; }                                             \
- (BOOL)usesBGRAPixelOrder { return _core.usesBGRAPixelOrder; }                                      \
- (double)framesPerSecond { return _core.framesPerSecond; }                                          \
- (void)reset { [_core reset]; }                                                                     \
- (void)setSavePath:(NSString *)path { (void)path; }                                                 \
- (void)flushSaveData {}                                                                             \
- (void)runFrame { [_core runFrame]; }                                                               \
- (void)setKeys:(uint32_t)keys { (void)keys; }                                                       \
- (void)setGBPalette:(const uint32_t *)colors { (void)colors; }                                      \
- (BOOL)isDMGPaletteApplicable { return NO; }                                                        \
- (const uint32_t *)frameBuffer { return [_core frameBuffer]; }                                      \
- (CGImageRef)createFrameImage { return [_core createFrameImage]; }                                  \
- (CGImageRef)createDualScreenFrameImage { return NULL; }                                            \
- (BOOL)saveStateToPath:(NSString *)path { (void)path; return NO; }                                  \
- (BOOL)loadStateFromPath:(NSString *)path { (void)path; return NO; }                                \
- (NSInteger)readMemoryAtAddress:(uint32_t)a into:(uint8_t *)b length:(NSInteger)l {                 \
    (void)a; (void)b; (void)l; return 0; }                                                           \
- (void)setSpeedMultiplier:(int)m { (void)m; }                                                       \
- (unsigned int)audioSampleRate { return _core.audioSampleRate; }                                    \
- (NSInteger)readAudioSamples:(int16_t *)b count:(NSInteger)c { (void)b; (void)c; return 0; }        \
- (unsigned int)consumePendingAudioRate { return 0; }                                                \
- (void)initRewind:(NSInteger)s { (void)s; }                                                         \
- (void)rewindAppend {}                                                                              \
- (BOOL)rewindFrames:(NSInteger)c { (void)c; return NO; }                                            \
- (void)shutdown { [_core shutdown]; }                                                               \
- (BOOL)addCheatCode:(NSString *)code type:(int)type { (void)code; (void)type; return NO; }          \
- (void)clearCheats {}                                                                               \
- (void)touchScreenAtX:(int)x y:(int)y { (void)x; (void)y; }                                         \
- (void)touchScreenRelease {}

#define SIM_DEFAULT_LOAD - (BOOL)loadROMAtPath:(NSString *)path { return [_core loadROMAtPath:path]; }

// The optional player-2 entry point, on exactly the cores whose real bridge
// has it (MultiControllerTests and NewConsoleControlsAuditTests check it):
// Mesen, PCSX, N64, BlastEm.
#define SIM_PLAYER_KEYS - (void)setKeys:(uint32_t)keys player:(NSInteger)player { (void)keys; (void)player; }

// MARK: SNES, NES, Master System, Game Gear (MesenBridge.mm:641-691, 695-716)

@implementation MesenBridge { SimStubCore *_core; }
- (instancetype)init {
    if ((self = [super init])) { _core = [SimStubCore new]; [self configureFor:@"sfc"]; }
    return self;
}
/// The real bridge picks its console from the file's extension at load.
- (void)configureFor:(NSString *)ext {
    NSInteger w = SNESBufferWidth, h = SNESBufferHeight;
    CGFloat aspect = 8.0 / 7.0;
    if ([ext isEqualToString:@"nes"]) { w = NESBufferWidth; h = NESBufferHeight; aspect = (CGFloat)w / (CGFloat)h; }
    else if ([ext isEqualToString:@"sms"]) { w = SMSBufferWidth; h = SMSBufferHeight; aspect = (CGFloat)w / (CGFloat)h; }
    else if ([ext isEqualToString:@"gg"]) { w = GGBufferWidth; h = GGBufferHeight; aspect = (CGFloat)w / (CGFloat)h; }
    [_core configureWidth:w height:h stride:w maxHeight:h aspect:aspect fps:60.0 sampleRate:48000 bgra:YES touch:NO];
}
SIM_FORWARDING_BRIDGE_BODY
SIM_PLAYER_KEYS
- (BOOL)loadROMAtPath:(NSString *)path {
    [self configureFor:path.pathExtension.lowercaseString];
    return [_core loadROMAtPath:path];
}
- (void)awaitDisplayFrame {}
- (void)setConnectedPlayers:(NSInteger)count { (void)count; }
/// Same as MesenBridge.mm:1653: the code with its separators removed.
+ (NSString *)sega8BitProActionReplayDigits:(NSString *)code {
    NSString *digits = code;
    for (NSString *separator in @[@":", @" ", @"-"]) {
        digits = [digits stringByReplacingOccurrencesOfString:separator withString:@""];
    }
    return digits;
}
@end

// MARK: PlayStation (PCSXBridge.mm:519-520, 560-584)

@implementation PS1Disc
- (NSUInteger)index { return 0; }
- (NSString *)label { return @""; }
- (BOOL)labelIsFallback { return YES; }
@end

@implementation PCSXBridge { SimStubCore *_core; }
- (instancetype)init {
    if ((self = [super init])) {
        _core = [SimStubCore new];
        [_core configureWidth:320 height:240 stride:PS1MaxBufferWidth maxHeight:PS1MaxBufferHeight
                       aspect:4.0 / 3.0 fps:59.94 sampleRate:44100 bgra:YES touch:NO];
    }
    return self;
}
SIM_FORWARDING_BRIDGE_BODY
SIM_DEFAULT_LOAD
SIM_PLAYER_KEYS
- (void)setSaveDirectory:(NSString *)path { (void)path; }
- (void)setLeftStickX:(float)x y:(float)y player:(NSInteger)player { (void)x; (void)y; (void)player; }
- (void)setRightStickX:(float)x y:(float)y player:(NSInteger)player { (void)x; (void)y; (void)player; }
- (void)pressAnalogModeButton {}
- (void)pressAnalogModeButtonForPlayer:(NSInteger)player { (void)player; }
- (BOOL)isMultiDisc { return NO; }
- (NSArray<PS1Disc *> *)discs { return @[]; }
- (NSUInteger)currentDiscIndex { return 0; }
- (BOOL)changeToDiscAtIndex:(NSUInteger)index { (void)index; return NO; }
@end

// MARK: Nintendo 64 (N64Bridge.mm:589-590, 650-666; RGBA, not BGRA)

@implementation N64Bridge { SimStubCore *_core; }
- (instancetype)init {
    if ((self = [super init])) {
        _core = [SimStubCore new];
        [_core configureWidth:640 height:240 stride:N64MaxBufferWidth maxHeight:N64MaxBufferHeight
                       aspect:4.0 / 3.0 fps:60.0 sampleRate:44100 bgra:NO touch:NO];
    }
    return self;
}
SIM_FORWARDING_BRIDGE_BODY
SIM_DEFAULT_LOAD
SIM_PLAYER_KEYS
- (void)setStickX:(float)x y:(float)y player:(NSInteger)player { (void)x; (void)y; (void)player; }
- (void)setCStickX:(float)x y:(float)y player:(NSInteger)player { (void)x; (void)y; (void)player; }
/// No real state exists here, so the file form is the state unchanged and
/// reading one back refuses (N64StateFile tests are device-only).
+ (NSData *)stateFileDataFromState:(NSData *)state { return state; }
+ (NSData *)stateFromStateFileData:(NSData *)file expectedLength:(NSInteger)length { (void)file; (void)length; return nil; }
@end

// MARK: Mega Drive (BlastEmBridge.mm:351-353, 384-402)

@implementation BlastEmBridge { SimStubCore *_core; }
- (instancetype)init {
    if ((self = [super init])) {
        _core = [SimStubCore new];
        [_core configureWidth:320 height:224 stride:MDMaxBufferWidth maxHeight:MDMaxBufferHeight
                       aspect:4.0 / 3.0 fps:59.92 sampleRate:53267 bgra:YES touch:NO];
    }
    return self;
}
SIM_FORWARDING_BRIDGE_BODY
SIM_DEFAULT_LOAD
SIM_PLAYER_KEYS
/// Refuses every file: nothing here can read a BlastEm state.
+ (BOOL)isLoadableStateFile:(NSData *)file { (void)file; return NO; }
@end

// MARK: PSP (PSPBridge.mm:654-655, 708-717; RGBA)

@implementation PSPBridge { SimStubCore *_core; }
- (instancetype)init {
    if ((self = [super init])) {
        _core = [SimStubCore new];
        [_core configureWidth:PSPMaxBufferWidth height:PSPMaxBufferHeight stride:PSPMaxBufferWidth
                    maxHeight:PSPMaxBufferHeight aspect:480.0 / 272.0 fps:60.0 / 1.001
                   sampleRate:44100 bgra:NO touch:NO];
    }
    return self;
}
SIM_FORWARDING_BRIDGE_BODY
SIM_DEFAULT_LOAD
- (BOOL)isMemoryReadable { return NO; }
- (void)setStickX:(float)x y:(float)y { (void)x; (void)y; }
- (void)setMemoryStickDirectory:(NSString *)path { (void)path; }
+ (NSData *)stateFileDataFromState:(NSData *)state { return state; }
+ (NSData *)stateFromStateFileData:(NSData *)file { (void)file; return nil; }
@end

// MARK: Nintendo 3DS (CTRBridge.mm:918-920, 951-962; RGBA, the two screens stacked 400x480)

@implementation CTRBridge { SimStubCore *_core; }
@synthesize cameraHandler = _cameraHandler;
- (instancetype)init {
    if ((self = [super init])) {
        _core = [SimStubCore new];
        [_core configureWidth:CTRPictureWidth height:CTRPictureHeight stride:CTRPictureWidth
                    maxHeight:CTRPictureHeight aspect:400.0 / 480.0 fps:60.0
                   sampleRate:32728 bgra:NO touch:NO];
    }
    return self;
}
SIM_FORWARDING_BRIDGE_BODY
SIM_DEFAULT_LOAD
- (void)setStickX:(float)x y:(float)y { (void)x; (void)y; }
- (void)setCStickX:(float)x y:(float)y { (void)x; (void)y; }
- (void)setMicBlowActive:(BOOL)active { (void)active; }
- (void)setAccelerationX:(float)ax y:(float)ay z:(float)az
               rotationX:(float)gx y:(float)gy z:(float)gz {
    (void)ax; (void)ay; (void)az; (void)gx; (void)gy; (void)gz;
}
- (void)deliverCameraFrame:(const void *)pixels width:(NSInteger)width height:(NSInteger)height
               bytesPerRow:(NSInteger)bytesPerRow {
    (void)pixels; (void)width; (void)height; (void)bytesPerRow;
}
- (void)setSystemDirectory:(NSString *)path { (void)path; }
@end

// MARK: - Archives (libarchive is device-only): every archive is refused

extern "C" GameArchiveListing *GameArchiveList(const char *path, GameArchiveStatus *status) {
    (void)path;
    if (status) *status = GameArchiveUnsupported;
    return NULL;
}

extern "C" void GameArchiveListingFree(GameArchiveListing *listing) {
    (void)listing;  // GameArchiveList never allocates one here.
}

extern "C" GameArchiveStatus GameArchiveExtract(const char *path, const size_t *indices,
                                                const char *const *files, size_t count,
                                                const char *directory) {
    (void)path; (void)indices; (void)files; (void)count; (void)directory;
    return GameArchiveUnsupported;
}

// MARK: - Disc reading (libchdr lives in the device-only PCSX library)
//
// A plain file reader: enough for a `.iso` and a `.bin`, which is what the PSP
// probe and the achievements hash read. A `.chd` or `.cso` opens as raw bytes
// and simply finds nothing, the honest answer without a decompressor. Unlike
// the real reader, IsFlatImage is 0 for those: no file here is decoded.

namespace {
struct SimDiscHandle { FILE *file; int flat; };

bool SimDiscHasExtension(const char *path, const char *ext) {
    const char *dot = strrchr(path, '.');
    return dot && strcasecmp(dot + 1, ext) == 0;
}
}

extern "C" void *RADiscOpen(const char *path) {
    if (!path) return NULL;
    FILE *file = fopen(path, "rb");
    if (!file) return NULL;
    SimDiscHandle *h = (SimDiscHandle *)calloc(1, sizeof(SimDiscHandle));
    if (!h) { fclose(file); return NULL; }
    h->file = file;
    h->flat = (SimDiscHasExtension(path, "chd") || SimDiscHasExtension(path, "cso")) ? 0 : 1;
    return h;
}

extern "C" int RADiscIsFlatImage(void *handle) {
    SimDiscHandle *h = (SimDiscHandle *)handle;
    return h ? h->flat : 0;
}

extern "C" void RADiscSeek(void *handle, int64_t offset, int origin) {
    SimDiscHandle *h = (SimDiscHandle *)handle;
    if (h && h->file) fseeko(h->file, (off_t)offset, origin);
}

extern "C" int64_t RADiscTell(void *handle) {
    SimDiscHandle *h = (SimDiscHandle *)handle;
    return (h && h->file) ? (int64_t)ftello(h->file) : 0;
}

extern "C" size_t RADiscRead(void *handle, void *buffer, size_t requestedBytes) {
    SimDiscHandle *h = (SimDiscHandle *)handle;
    if (!h || !h->file || !buffer) return 0;
    return fread(buffer, 1, requestedBytes, h->file);
}

extern "C" void RADiscClose(void *handle) {
    SimDiscHandle *h = (SimDiscHandle *)handle;
    if (!h) return;
    if (h->file) fclose(h->file);
    free(h);
}

#endif // TARGET_OS_SIMULATOR
