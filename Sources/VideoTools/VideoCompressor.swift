
import Foundation
import VideoToolbox

//TODO: untangle this from the writer please. Those should be seperate
// pop a callback in there
public class VideoCompressor {
    
    private var session: VTCompressionSession!
    //var writer: VideoFileWriter!

    public var handler : ((CMSampleBuffer) -> Void)? = nil
  
    let callback: VTCompressionOutputCallback = { ref, _, status, _, buffer in
        
        guard
          let ref    = ref,
          let buffer = buffer
        else { return }
        
        let compressor = Unmanaged<VideoCompressor>.fromOpaque(ref).takeUnretainedValue()
        compressor.handler?( buffer )
        //compressor.writer.append (buffer )
    }

  
    public init(width: Int32, height: Int32) {
        //self.writer = writer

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

        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_RealTime, value: kCFBooleanTrue)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_ProfileLevel, value: kVTProfileLevel_H264_Main_AutoLevel)
        VTCompressionSessionPrepareToEncodeFrames(session)
    }

  
    public func encode(pixelBuffer: CVPixelBuffer, presentationTimeStamp: CMTime) {
        
        var flags: VTEncodeInfoFlags = []
        
        VTCompressionSessionEncodeFrame(
            session,
            imageBuffer          : pixelBuffer,
            presentationTimeStamp: presentationTimeStamp,
            duration             : .invalid,
            frameProperties      : nil,
            sourceFrameRefcon    : nil,
            infoFlagsOut         : &flags
        )
    }

    public func finish() {
        VTCompressionSessionCompleteFrames(session, untilPresentationTimeStamp: .invalid)
        VTCompressionSessionInvalidate(session)
    }
  
}

