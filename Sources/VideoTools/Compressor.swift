
import Foundation
import VideoToolbox


/*
  Not quite the reverse of the decompress stage, because we dont have so much
  hopping about to do, we just set up the sesh and throw pixbuffs at it
 
*/

public class Compressor {
    
    // yeah, I know, I hate the new result type so bad
    public enum Error : Swift.Error {
      case compressor(OSStatus)
    }
  
    private var session: VTCompressionSession!
    public  var handler: ((Result<CMSampleBuffer,Error>) -> Void)? = nil
  

  
    public init ( width: Int32, height: Int32, realtime: Bool ) {
        
        /*
          your regular old C pointer callback dance
        */
        let callback: VTCompressionOutputCallback = { ctxt, _, status, _, buffer in
            
            let compressor = Unmanaged<Compressor>.fromOpaque(ctxt!).takeUnretainedValue()
            
            if let buffer = buffer {
              compressor.handler?( .success(buffer) )
            }
            else {
              compressor.handler?( .failure(.compressor(status)) )
            }
        }

        // set up the sesh
        VTCompressionSessionCreate(
            allocator              : kCFAllocatorDefault,
            width                  : width,
            height                 : height,
            codecType              : kCMVideoCodecType_H264,
            encoderSpecification   : nil,
            imageBufferAttributes  : nil,
            compressedDataAllocator: nil,
            outputCallback         : callback,
            refcon                 : Unmanaged.passUnretained(self).toOpaque(),
            compressionSessionOut  : &session
        )
        
        /*
          set some options, h/w acc is enabled by default,
          
          If we were streaming we would want realtime, if we are writing to a file, we would
          prefer the compressor to be a bit more discerning, not drop frames for instance
          if it can't keep up. we theoretically get better quality
        */
        if realtime {
          VTSessionSetProperty(session, key: kVTCompressionPropertyKey_RealTime, value: kCFBooleanTrue)
        }
        else {
          VTSessionSetProperty(session, key: kVTCompressionPropertyKey_RealTime, value: kCFBooleanFalse)
        }
        // just gonna leave this one on main auto, b/c I don't know enough to pick a differnt one,
        // and it seems to be the one most people use in examples.
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_ProfileLevel, value: kVTProfileLevel_H264_Main_AutoLevel)
        
        VTCompressionSessionPrepareToEncodeFrames(session)
    }

  
    /*
      do the thing, really.
    */
    public func encode ( pixelBuffer: CVPixelBuffer, pts: CMTime ) {
        
        var flags: VTEncodeInfoFlags = []
        
        VTCompressionSessionEncodeFrame (
            session,
            imageBuffer          : pixelBuffer,
            presentationTimeStamp: pts,
            duration             : .invalid,
            frameProperties      : nil,
            sourceFrameRefcon    : nil,
            infoFlagsOut         : &flags
        )
    }

    // this
    public func finish() {
        VTCompressionSessionCompleteFrames(session, untilPresentationTimeStamp: .invalid)
        VTCompressionSessionInvalidate(session)
    }
  
}

