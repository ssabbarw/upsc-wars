#import "GeneratedPluginRegistrant.h"
#import <zlib.h>

// inflateInit2 is a macro, so expose a real function for Swift.
static inline int UWQInflateInit(z_streamp strm) {
  return inflateInit2(strm, 15);
}
