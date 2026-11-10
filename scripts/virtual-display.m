// 開発用：外部モニターの代わりに仮想ディスプレイを作る。終了（Ctrl+C）すると消える。
// CGVirtualDisplay は macOS の非公開 API（DeskPad と同じ方法）。アプリ本体では使わない。
//
//   clang -fobjc-arc -framework Foundation -framework CoreGraphics scripts/virtual-display.m -o ~/Library/Caches/pultora-build/virtual-display
//   ~/Library/Caches/pultora-build/virtual-display [幅 高さ]   # 既定 1920 1080
#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>

@interface CGVirtualDisplayDescriptor : NSObject
@property(retain, nonatomic) dispatch_queue_t queue;
@property(retain, nonatomic) NSString *name;
@property(nonatomic) unsigned int maxPixelsWide;
@property(nonatomic) unsigned int maxPixelsHigh;
@property(nonatomic) CGSize sizeInMillimeters;
@property(nonatomic) unsigned int productID;
@property(nonatomic) unsigned int vendorID;
@property(nonatomic) unsigned int serialNum;
@end

@interface CGVirtualDisplayMode : NSObject
- (instancetype)initWithWidth:(unsigned int)width height:(unsigned int)height refreshRate:(double)refreshRate;
@end

@interface CGVirtualDisplaySettings : NSObject
@property(retain, nonatomic) NSArray *modes;
@property(nonatomic) unsigned int hiDPI;
@end

@interface CGVirtualDisplay : NSObject
@property(readonly, nonatomic) CGDirectDisplayID displayID;
- (instancetype)initWithDescriptor:(CGVirtualDisplayDescriptor *)descriptor;
- (BOOL)applySettings:(CGVirtualDisplaySettings *)settings;
@end

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        unsigned int width = argc > 2 ? (unsigned int)atoi(argv[1]) : 1920;
        unsigned int height = argc > 2 ? (unsigned int)atoi(argv[2]) : 1080;

        CGVirtualDisplayDescriptor *descriptor = [CGVirtualDisplayDescriptor new];
        descriptor.queue = dispatch_get_main_queue();
        descriptor.name = @"Pultora Test Display";
        descriptor.maxPixelsWide = width;
        descriptor.maxPixelsHigh = height;
        descriptor.sizeInMillimeters = CGSizeMake(1600, 900);   // 教室のプロジェクター程度（Retina 扱いにならない）
        descriptor.productID = 0x5054;
        descriptor.vendorID = 0x5054;
        descriptor.serialNum = 1;

        CGVirtualDisplay *display = [[CGVirtualDisplay alloc] initWithDescriptor:descriptor];
        if (!display) {
            fprintf(stderr, "仮想ディスプレイを作れませんでした\n");
            return 1;
        }
        CGVirtualDisplaySettings *settings = [CGVirtualDisplaySettings new];
        settings.hiDPI = 0;
        settings.modes = @[ [[CGVirtualDisplayMode alloc] initWithWidth:width height:height refreshRate:60] ];
        if (![display applySettings:settings]) {
            fprintf(stderr, "解像度を設定できませんでした\n");
            return 1;
        }
        printf("仮想ディスプレイ %u を作りました（%u x %u）。Ctrl+C で消えます\n", display.displayID, width, height);
        fflush(stdout);
        dispatch_main();
    }
}
