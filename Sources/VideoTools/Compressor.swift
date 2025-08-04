
import Foundation
import VideoToolbox


/*
  Not quite the reverse of the decompress stage, because we dont have so much
  hopping about to do, we just set up the sesh and throw pixbuffs at it
  
  NB: like the decompressor, the compressor will recreate a new session if you start feeding it
      frames with different dimensions but this may or may not be helpful depending on where
      you are sending the video. VLC for example will happily change size, QT will not.
      Caveat Emptor and no refunds.
*/

public class Compressor {
    
    // yeah, I know, I hate the new result type so bad
    public enum Error : Swift.Error {
      case compressor ( OSStatus )
    }
  
    private var session: VTCompressionSession!
    public  var handler: ((Result<CMSampleBuffer,Error>) -> Void)? = nil
  
    var width     : size_t
    var height    : size_t
    let realtime  : Bool
    let seshprops : [CFString : CFTypeRef]
  
    public init ( width: Int32, height: Int32, realtime: Bool, seshprops: [CFString : CFTypeRef] = [:] ) {
        
        self.width     = size_t ( width  )
        self.height    = size_t ( height )
        self.realtime  = realtime
        self.seshprops = seshprops
      
        createSession ( height: height, width: width, realtime: realtime, seshprops: seshprops )
     
    }

    func createSession ( height: Int32, width : Int32, realtime: Bool, seshprops: [CFString : CFTypeRef] ) {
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
      VTCompressionSessionCreate (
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
      
      
      // if we want to override these or add extra, we can use the passed in dict
      for (key,value) in seshprops {
        VTSessionSetProperty ( session, key: key, value: value )
      }
      
      VTCompressionSessionPrepareToEncodeFrames(session)
    }
  
  
  
    /*
      do the thing, really.
    */
    public func compress ( _ pixelBuffer: CVPixelBuffer, pts: CMTime ) {
        
        let height = CVPixelBufferGetHeight(pixelBuffer)
        let width  = CVPixelBufferGetWidth (pixelBuffer)
      
        if (height != self.height) || (width != self.width) {
          finish()
          createSession ( height: Int32(height), width: Int32(width), realtime: self.realtime, seshprops: self.seshprops )
          self.height = height
          self.width  = width
          print("created compressor session")
        }
      
        var flags: VTEncodeInfoFlags = []
        
        VTCompressionSessionEncodeFrame (
            session,
            imageBuffer          : pixelBuffer,
            presentationTimeStamp: pts,
            duration             : CMTime(value: 1, timescale: pts.timescale),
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

