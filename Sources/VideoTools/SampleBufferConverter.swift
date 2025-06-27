
import Foundation
import AVFoundation



/*
  If all we want to do is write to file, we can just throw pixbuffers at the compressor
  but if we want to actually look at them on screen, especially using AVSampleBufferDisplayLayer,
  which we do, because otherwise we are just converting to a CGImage with no sense of timing
  like some kind of cave man we need a CMSampleBuffer
 
  Now theoretically, we could just throw them at the compressor and then at a AVSampleBufferDisplayLayer,
  and do both at once, but then it would just have to uncompress them again, which seems shitty.
 
*/

public class SampleBufferConvertor {
  
  public init() {}

  /*
    so previously I tried to run a clock in here, but it gets... messy and so bring your own
    presentation time, and don;t even get me started on CMTime, I mean, srsly, WTF?
  */
  
  public func make(from pixelBuffer: CVPixelBuffer, presentationTime: CMTime) -> CMSampleBuffer? {
    
    var formatDesc: CMVideoFormatDescription?
      
    let fstatus = CMVideoFormatDescriptionCreateForImageBuffer (
      allocator           : kCFAllocatorDefault,
      imageBuffer         : pixelBuffer,
      formatDescriptionOut: &formatDesc
    )

    guard fstatus == noErr, let formatDescription = formatDesc else {
      print("Failed to create format description: \(fstatus)")
      return nil
    }

    var timing = CMSampleTimingInfo(
        duration             : .invalid,
        presentationTimeStamp: presentationTime,
        decodeTimeStamp      : .invalid
    )

    
    var sampleBuffer: CMSampleBuffer?
    
    let bstatus = CMSampleBufferCreateReadyWithImageBuffer (
      allocator        : kCFAllocatorDefault,
      imageBuffer      : pixelBuffer,
      formatDescription: formatDescription,
      sampleTiming     : &timing,
      sampleBufferOut  : &sampleBuffer
    )

    guard bstatus == noErr else {
      print("Failed to create sample buffer: \(bstatus)")
      return nil
    }

    return sampleBuffer
  }

  
}




