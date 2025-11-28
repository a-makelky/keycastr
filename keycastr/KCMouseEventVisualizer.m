//  Copyright (c) 2022-2023 Andrew Kitchen
//
//  All rights reserved.
//
//  Redistribution and use in source and binary forms, with or without modification,
//  are permitted provided that the following conditions are met:
//
//  *    Redistributions of source code must retain the above copyright notice, this
//       list of conditions and the following disclaimer.
//  *    Redistributions in binary form must reproduce the above copyright notice,
//       this list of conditions and the following disclaimer in the documentation
//       and/or other materials provided with the distribution.
//  *    Neither the name KeyCastr nor the names of its contributors may be used to
//       endorse or promote products derived from this software without specific
//       prior written permission.
//
//  THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
//  AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
//  WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED.
//  IN NO EVENT SHALL THE COPYRIGHT OWNER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT,
//  INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING,
//  BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
//  DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF
//  LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE
//  OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF
//  ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

#if !__has_feature(objc_arc)
#error "ARC is required for this file -- enable with --fobjc-arc"
#endif

#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#import "KCMouseEventVisualizer.h"
#import "KCMouseEvent.h"
#import "NSUserDefaults+Utility.h"
#import "KCKeycastrEvent.h"

static CGFloat const kKCMouseVisualizerRadius = 22.0;

@interface KCMouseVisualizerWindow : NSWindow

- (void)updateWithMouseEvent:(KCMouseEvent *)event isContinuousMode:(BOOL)isContinuousMode;

@end

#pragma mark - KCMouseEventVisualizer

@interface KCMouseEventVisualizer ()

@property (nonatomic, strong) NSArray<NSString *> *mouseDisplayOptionNames;
@property (nonatomic, strong) KCMouseVisualizerWindow *window;
@property (nonatomic, strong) id mouseMovedMonitor;

@end

@implementation KCMouseEventVisualizer 

@synthesize selectedMouseDisplayOptionIndex = _selectedMouseDisplayOptionIndex;

static NSString *kKCMouseVisualizerDisplayOptionKey = @"mouse.displayOption";

- (instancetype)init {
    if (!(self = [super init])) {
        return nil;
    }

    _mouseDisplayOptionNames = @[@"None",
            @"With Mouse Pointer",
            @"With Current Visualizer",
            @"With Pointer and Visualizer",
            @"Continuous Spotlight"
    ];

    self.selectedMouseDisplayOptionIndex = [NSUserDefaults.standardUserDefaults integerForKey:kKCMouseVisualizerDisplayOptionKey];

    return self;
}

- (void)dealloc {
    [self releaseWindow];
    [self stopMouseMovedMonitoring];
}

- (void)createWindow {
    if (NSApp == nil) return;
    
    CGFloat diameter = 2 * kKCMouseVisualizerRadius;
    _window = [[KCMouseVisualizerWindow alloc] initWithContentRect:NSMakeRect(0, 0, diameter, diameter)
                                                         styleMask:NSWindowStyleMaskBorderless
                                                           backing:NSBackingStoreBuffered
                                                             defer:NO];
    [_window orderFrontRegardless];
}

- (void)releaseWindow {
    [_window orderOut:self];
    _window = nil;
}

- (BOOL)isMouseUp:(KCMouseEvent *)mouseEvent {
    return mouseEvent.type == NSEventTypeLeftMouseUp
    || mouseEvent.type == NSEventTypeRightMouseUp
    || mouseEvent.type == NSEventTypeOtherMouseUp;
}

- (void)startMouseMovedMonitoring {
    if (_mouseMovedMonitor != nil) {
        return; // Already monitoring
    }

    __weak typeof(self) weakSelf = self;
    _mouseMovedMonitor = [NSEvent addGlobalMonitorForEventsMatchingMask:NSEventMaskMouseMoved
                                                                handler:^(NSEvent *event) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf) {
            KCMouseEvent *mouseEvent = [KCMouseEvent eventWithNSEvent:event];
            [strongSelf.window updateWithMouseEvent:mouseEvent isContinuousMode:YES];
        }
    }];
}

- (void)stopMouseMovedMonitoring {
    if (_mouseMovedMonitor) {
        [NSEvent removeMonitor:_mouseMovedMonitor];
        _mouseMovedMonitor = nil;
    }
}

- (BOOL)isContinuousSpotlightMode {
    return [self.currentMouseDisplayOptionName isEqualToString:@"Continuous Spotlight"];
}

- (void)noteMouseEvent:(KCMouseEvent *)mouseEvent {
    BOOL isContinuous = [self isContinuousSpotlightMode];

    // In continuous mode, handle all events in the window
    if (isContinuous) {
        [_window updateWithMouseEvent:mouseEvent isContinuousMode:YES];
    }
    // Options 1 & 3: show clicks only (MouseUp should always be sent for consistency)
    else if (self.selectedMouseDisplayOptionIndex == 1 ||
             self.selectedMouseDisplayOptionIndex == 3 ||
             [self isMouseUp:mouseEvent]) {
        [_window updateWithMouseEvent:mouseEvent isContinuousMode:NO];
    }

    // Options 2 & 3 include displaying mouse events in the keystroke visualizer
    if (self.selectedMouseDisplayOptionIndex == 2 ||
        self.selectedMouseDisplayOptionIndex == 3) {
        [self.delegate mouseEventVisualizer:self didNoteMouseEvent:mouseEvent];
    }
}

- (BOOL)isEnabled {
    return (self.selectedMouseDisplayOptionIndex > 0);
}

#pragma mark - KCMouseDisplayOptionsProvider

- (NSString *)currentMouseDisplayOptionName {
    return self.mouseDisplayOptionNames[self.selectedMouseDisplayOptionIndex];
}

- (void)setCurrentMouseDisplayOptionName:(NSString *)currentMouseDisplayOptionName {
    self.selectedMouseDisplayOptionIndex = [self.mouseDisplayOptionNames indexOfObject:currentMouseDisplayOptionName];
}

- (void)setSelectedMouseDisplayOptionIndex:(NSInteger)selectedMouseDisplayOptionIndex {
    _selectedMouseDisplayOptionIndex = selectedMouseDisplayOptionIndex;

    [[NSUserDefaults standardUserDefaults] setInteger:selectedMouseDisplayOptionIndex
                                               forKey:kKCMouseVisualizerDisplayOptionKey];

    [self selectedMouseDisplayOptionDidChange:selectedMouseDisplayOptionIndex];
}

- (void)selectedMouseDisplayOptionDidChange:(NSInteger)selectedMouseDisplayOptionIndex {
    BOOL isContinuous = [self isContinuousSpotlightMode];

    // if NONE then release the window and stop monitoring
    if (selectedMouseDisplayOptionIndex == 0) {
        [self releaseWindow];
        [self stopMouseMovedMonitoring];
    } else {
        if (_window == nil) {
            [self createWindow];
        }

        // Start/stop mouse tracking based on mode
        if (isContinuous) {
            [self startMouseMovedMonitoring];
        } else {
            [self stopMouseMovedMonitoring];
        }
    }
}

@end

#pragma mark - KCMouseVisualizerWindow

@interface KCMouseVisualizerWindow ()

@property (nonatomic, strong) CAShapeLayer *circle;
@property (nonatomic, strong) CABasicAnimation *animation;
@property (nonatomic, assign) BOOL isInClickedState;

@end

@implementation KCMouseVisualizerWindow

- (instancetype)initWithContentRect:(NSRect)contentRect styleMask:(NSWindowStyleMask)styleMask backing:(NSBackingStoreType)backing defer:(BOOL)defer {
    if (!(self = [super initWithContentRect:contentRect styleMask:styleMask backing:backing defer:defer]))
        return nil;

    [self setLevel:NSScreenSaverWindowLevel];
    [self setOpaque:NO];

    [self setBackgroundColor:[NSColor clearColor]];
    [self setAlphaValue:1];

    [self setCollectionBehavior:NSWindowCollectionBehaviorCanJoinAllSpaces];

    // TODO: this should be its own color config.
    [[NSUserDefaultsController sharedUserDefaultsController] addObserver:self forKeyPath:@"values.default.bezelColor" options:NSKeyValueObservingOptionNew context:NULL];

    return self;
}

- (void)dealloc {
    [[NSUserDefaultsController sharedUserDefaultsController] removeObserver:self forKeyPath:@"values.default.bezelColor"];
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary<NSKeyValueChangeKey,id> *)change context:(void *)context {
    if ([keyPath isEqualToString:@"values.default.bezelColor"]) {
        [self.circle removeFromSuperlayer];
        self.circle = nil;
    }
}

- (void)updateWithMouseEvent:(KCMouseEvent *)event isContinuousMode:(BOOL)isContinuousMode {
    if (!self.circle) {
        [self createCircleLayer];
    }

    // Update position for all movement events
    if (event.type == NSEventTypeMouseMoved ||
        event.type == NSEventTypeLeftMouseDragged ||
        event.type == NSEventTypeRightMouseDragged ||
        event.type == NSEventTypeOtherMouseDragged ||
        event.type == NSEventTypeLeftMouseDown ||
        event.type == NSEventTypeRightMouseDown ||
        event.type == NSEventTypeOtherMouseDown) {
        NSPoint origin = NSMakePoint(event.locationInWindow.x - kKCMouseVisualizerRadius,
                                    event.locationInWindow.y - kKCMouseVisualizerRadius);
        [self setFrameOrigin:origin];
    }

    switch (event.type) {
        case NSEventTypeMouseMoved: {
            // Only relevant in continuous mode
            if (isContinuousMode && !self.isInClickedState) {
                [self setHoverState];
            }
            break;
        }

        case NSEventTypeLeftMouseDown:
        case NSEventTypeRightMouseDown:
        case NSEventTypeOtherMouseDown: {
            self.isInClickedState = YES;
            [self setClickedState];
            break;
        }

        case NSEventTypeLeftMouseDragged:
        case NSEventTypeRightMouseDragged:
        case NSEventTypeOtherMouseDragged: {
            // Position already updated above
            break;
        }

        case NSEventTypeLeftMouseUp:
        case NSEventTypeRightMouseUp:
        case NSEventTypeOtherMouseUp: {
            self.isInClickedState = NO;

            if (isContinuousMode) {
                // Return to hover state
                [self setHoverState];
            } else {
                // Traditional fade-out
                [self fadeOut];
            }
            break;
        }

        default:
            break;
    }
}

- (void)createCircleLayer {
    self.circle = [CAShapeLayer layer];

    CGFloat diameter = 2 * kKCMouseVisualizerRadius;
    CGFloat lineWidth = 2.0;
    NSBezierPath *path = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(lineWidth, lineWidth, diameter - 2 * lineWidth, diameter - 2 * lineWidth)
                                                         xRadius:kKCMouseVisualizerRadius
                                                         yRadius:kKCMouseVisualizerRadius];
    CGMutablePathRef pathRef = [self newCGPathWithBezierPath:path];
    self.circle.path = pathRef;
    CGPathRelease(pathRef);

    NSColor *bezelColor = [[NSUserDefaults standardUserDefaults] colorForKey:@"default.bezelColor"];
    self.circle.strokeColor = bezelColor.CGColor;
    self.circle.fillColor = CGColorCreateCopyWithAlpha(bezelColor.CGColor, 0.0);
    self.circle.lineWidth = lineWidth;
    self.circle.opacity = 0.0;

    [self.contentView.layer addSublayer:self.circle];
}

- (void)setHoverState {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];

    self.circle.opacity = 0.6;

    // Transparent fill for hover state
    NSColor *bezelColor = [[NSUserDefaults standardUserDefaults] colorForKey:@"default.bezelColor"];
    CGColorRef clearFill = CGColorCreateCopyWithAlpha(bezelColor.CGColor, 0.0);
    self.circle.fillColor = clearFill;
    CGColorRelease(clearFill);

    [CATransaction commit];
}

- (void)setClickedState {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];

    self.circle.opacity = 1.0;

    // Semi-transparent fill for clicked state
    NSColor *bezelColor = [[NSUserDefaults standardUserDefaults] colorForKey:@"default.bezelColor"];
    CGColorRef filledState = CGColorCreateCopyWithAlpha(bezelColor.CGColor, 0.25);
    self.circle.fillColor = filledState;
    CGColorRelease(filledState);

    [CATransaction commit];
}

- (void)fadeOut {
    if (self.animation == nil) {
        self.animation = [CABasicAnimation animationWithKeyPath:@"opacity"];
        self.animation.fromValue = @1.0;
        self.animation.toValue = @0.0;
    }
    [self.circle addAnimation:self.animation forKey:@"opacityAnimation"];
    self.animation = nil;
    self.circle.opacity = 0.0;
}

- (CGMutablePathRef)newCGPathWithBezierPath:(NSBezierPath *)path {
    CGMutablePathRef cgPath = CGPathCreateMutable();
    NSInteger count = [path elementCount];

    for (NSInteger i = 0; i < count; i++) {
        NSPoint points[3];
        switch ([path elementAtIndex:i associatedPoints:points]) {
            case NSBezierPathElementMoveTo: {
                CGPathMoveToPoint(cgPath, NULL, points[0].x, points[0].y);
                break;
            }
            case NSBezierPathElementLineTo: {
                CGPathAddLineToPoint(cgPath, NULL, points[0].x, points[0].y);
                break;
            }
            case NSBezierPathElementCurveTo: {
                CGPathAddCurveToPoint(cgPath, NULL, points[0].x, points[0].y, points[1].x, points[1].y, points[2].x, points[2].y);
                break;
            }
            case NSBezierPathElementClosePath: {
                CGPathCloseSubpath(cgPath);
                break;
            }
            default:
                NSAssert(0, @"Invalid NSBezierPathElement");
        }
    }
    return cgPath;
}

@end
