
import Foundation
import AVFoundation

public class SampleBufferConvertor {
    // ok, we need a CMSampleTimingInfo, and we dont have one, so we need to create it
    // TODO: we should get the FPS value from somwehere else
    // and other stuff.
  
    let duration = CMTimeMake(value: 1, timescale: 30)
    var frameIdx : Int64 = 0
    
    public init() {}
  
    public func makeTimeInfo() -> CMSampleTimingInfo {
      
      let presentationTime = CMTimeMake(value: frameIdx, timescale: 30)
      
      frameIdx += 1
      
      return  CMSampleTimingInfo(
          duration             : duration,
          presentationTimeStamp: presentationTime,
          decodeTimeStamp      : CMTime.invalid
      )
    }
  
    public func makeSampleBuffer(from pixelBuffer: CVPixelBuffer, timing: CMSampleTimingInfo) -> CMSampleBuffer? {
      
      var newSampleBuffer: CMSampleBuffer?
      var formatDesc: CMVideoFormatDescription?
      
      CMVideoFormatDescriptionCreateForImageBuffer (
          allocator           : kCFAllocatorDefault,
          imageBuffer         : pixelBuffer,
          formatDescriptionOut: &formatDesc
      )

      CMSampleBufferCreateReadyWithImageBuffer(
          allocator        : kCFAllocatorDefault,
          imageBuffer      : pixelBuffer,
          formatDescription: formatDesc!,
          sampleTiming     : [timing],
          sampleBufferOut  : &newSampleBuffer
      )

      return newSampleBuffer
  }

  public func make ( from buff: CVPixelBuffer) -> CMSampleBuffer? {
    makeSampleBuffer ( from: buff, timing: makeTimeInfo() )
  }
  
  
  
  
  
//  import CoreMedia
//  import CoreVideo
//
  public func makeSampleBuffer(from pixelBuffer: CVPixelBuffer, presentationTime: CMTime) -> CMSampleBuffer? {
      var formatDesc: CMVideoFormatDescription?
      let status1 = CMVideoFormatDescriptionCreateForImageBuffer(allocator: kCFAllocatorDefault,
                                                                 imageBuffer: pixelBuffer,
                                                                 formatDescriptionOut: &formatDesc)

      guard status1 == noErr, let formatDescription = formatDesc else {
          print("Failed to create format description: \(status1)")
          return nil
      }

      var timing = CMSampleTimingInfo(
          duration: .invalid,
          presentationTimeStamp: presentationTime,
          decodeTimeStamp: .invalid
      )

      var sampleBuffer: CMSampleBuffer?
      let status2 = CMSampleBufferCreateReadyWithImageBuffer(allocator: kCFAllocatorDefault,
                                                             imageBuffer: pixelBuffer,
                                                             formatDescription: formatDescription,
                                                             sampleTiming: &timing,
                                                             sampleBufferOut: &sampleBuffer)

      guard status2 == noErr else {
          print("Failed to create sample buffer: \(status2)")
          return nil
      }

      return sampleBuffer
  }

  
}




