import Foundation
import VideoToolbox

// TODO: check through for fatal errors and build a cb if ther are any
//       we shoud also add a cb and property for video format change

public class Decompressor {
  
  public enum Error : Swift.Error {
    case decompress(OSStatus) // more please
  }
  
  
  var sps     : [UInt8] = []
  var pps     : [UInt8] = []
  var format  : CMFormatDescription? = nil
  var session : VTDecompressionSession? = nil
  
  public var frameHandler : ((Result<CVImageBuffer, Error>) -> Void)? = nil
  
  public init() {}
  
  
  
  public func packet (_ data: Data ) {
    
    
    let nalu = data[data.startIndex + 4] & 0x1F
    
    switch nalu {
      
      case 1, 5 : decode(data)
      
      case 7 :
        sps = Array( data[(data.startIndex + 4)...] )
        createVideoFormat()
      
      case 8 :
        pps = Array( data[(data.startIndex + 4)...] )
        createVideoFormat()
      
      default : break // ignore
    }
  }
  
  
  func decode( _ frame: Data) {
    
    // if neither of these is set, we do not yet have enough info to start decoding,
    // so we we will just bail
    guard let format = self.format, let session = self.session else { return }
    
    var blockSize  = frame.count
    var headerLen  = UInt32(frame.count - 4).byteSwapped // I like big ends and I cannot lie
    let headerData = Data(bytes: &headerLen, count: MemoryLayout<UInt32>.size)
    var frame      = headerData + frame[(frame.startIndex + 4)...]
    
    var blockBuffer : CMBlockBuffer? = nil
    
    let usmp = UnsafeMutablePointer<UInt8>.allocate(capacity: frame.count)
    frame.copyBytes(to: usmp, count: frame.count)
    
    let usmrp = UnsafeMutableRawPointer(usmp)
    
    
    let bbcresult = frame.withUnsafeMutableBytes { p_frame in
        CMBlockBufferCreateWithMemoryBlock (
          allocator        : kCFAllocatorDefault,
          memoryBlock      : usmrp,
          blockLength      : blockSize,
          blockAllocator   : kCFAllocatorDefault,
          customBlockSource: nil,
          offsetToData     : 0,
          dataLength       : blockSize,
          flags            : 0,
          blockBufferOut   : &blockBuffer
        )
      
    }
    
    guard let blockBuffer = blockBuffer else {
      print("failed to create block buffer \(bbcresult)")
      return
    }
    

    
    var sampleBuffer : CMSampleBuffer? = nil
    
    let sbcresult = CMSampleBufferCreate (
        allocator             : kCFAllocatorDefault,
        dataBuffer            : blockBuffer,
        dataReady             : true,
        makeDataReadyCallback : nil,
        refcon                : nil,
        formatDescription     : format,
        sampleCount           : 1,
        sampleTimingEntryCount: 0,
        sampleTimingArray     : nil,
        sampleSizeEntryCount  : 1,
        sampleSizeArray       : &blockSize,
        sampleBufferOut       : &sampleBuffer
    )
    
    guard let buffer = sampleBuffer else {
      print("decode : no buffer")
      return
    }
    
    
    var flags = VTDecodeInfoFlags(rawValue:0)
    
    let dcstatus = VTDecompressionSessionDecodeFrame (
      session,
      sampleBuffer: buffer,
      flags       : VTDecodeFrameFlags(rawValue: 0),
      frameRefcon : nil,
      infoFlagsOut: &flags
    )
    
    
    
    //print("decode status: \(dcstatus)")
    // OK, this appears to be working but now we need to see the frames, hmm.
    
  }
  
  //TODO: there should be an error path through here as well
  func createSession() {
    
    guard let format = self.format else {
      print("sesh create: no format")
      return
    }
    
    let callback: VTDecompressionOutputCallback = { ctxt, _, status, _, imageBuffer, pts, _ in
      print(pts == .invalid)
      let mself = Unmanaged<Decompressor>.fromOpaque(ctxt!).takeUnretainedValue()
      
      if let buffer = imageBuffer {
        mself.frameHandler?(.success(buffer))
      }
      else {
        mself.frameHandler?(.failure(.decompress(status)))
      }
      
    }
    
    var callbackRecord = VTDecompressionOutputCallbackRecord(
        decompressionOutputCallback: callback,
        decompressionOutputRefCon  : UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
    )
    
    let decoderSpec = [kVTVideoDecoderSpecification_EnableHardwareAcceleratedVideoDecoder : kCFBooleanTrue]
    let buffsepc    = [kCVPixelBufferPixelFormatTypeKey : kCVPixelFormatType_32BGRA as CFNumber]
    
    let status = VTDecompressionSessionCreate (
        allocator              : kCFAllocatorDefault,
        formatDescription      : format,
        decoderSpecification   : decoderSpec as CFDictionary,
        imageBufferAttributes  : buffsepc    as CFDictionary,
        outputCallback         : &callbackRecord,
        decompressionSessionOut: &session
    )
    print("sesh status : \(status)")
  }
  
  
  
  func createVideoFormat ()  {

    if sps.isEmpty || pps.isEmpty {
      print("waiting for sps and pps")
      return
    }
    
    var format : CMFormatDescription? = nil
    
    // we probably actually want to return that, TBH
    let status : OSStatus = sps.withUnsafeBufferPointer { p_sps in pps.withUnsafeBufferPointer { p_ppps in
        
        let params = [p_sps.baseAddress!, p_ppps.baseAddress!]
        let sizes  = [p_sps.count, p_ppps.count]
        
        return CMVideoFormatDescriptionCreateFromH264ParameterSets (
            allocator           : kCFAllocatorDefault,
            parameterSetCount   : 2,
            parameterSetPointers: params,
            parameterSetSizes   : sizes,
            nalUnitHeaderLength : 4,
            formatDescriptionOut: &format
          )
        }
    }
    //print("format creation status : \(status)")
    guard let format = format else {
      print("failed to create format")
      return
    }

    print(format)
    
    self.format = format
    
    if let session = self.session {
      if VTDecompressionSessionCanAcceptFormatDescription(session, formatDescription: format) == false {
        createSession()
      }
    }
    else {
      createSession()
    }
  }
}
