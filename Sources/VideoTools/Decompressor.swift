import Foundation
import VideoToolbox


/*
 OK, well, this is a H264 stream decoder, never thought I'd need on of those,
 but hey, you live, you learn.
 
 It will decode/decompress (some?) Annex B encoded byte streams.
 
 When I was originally writing this I had a bunch of docs open, but I've lost the
 links, anyhoo, this quite likely will not work on many and various streams, as we'll
 see
 
 H264 streams are made up of things called NALU, Network Abstraction Layer Units,
 there are, like, 30 some of these and you can see we are handling precisely 4,
 so, yeah.
 
 you may notice that none of them are for audio. my stream didn't have any,
 and emcoded that as a seperate AAC stream (see AACStreamTools) so I have
 no idea.
 
 anyway the important ones are SPS and PPS which contain video format paramaters and
 1 and 5 have, lets just say various bits of the actual video, depending, the important
 bit is that we can actually send them to a decoder. for decoding.
 
 H264 is complicated and I want to stay away from as much of it as possible
 
 anyhoo, we fling frames in here, it figures out the format, creates a hardware
 accellerated (probably) VTDecompression session and spits out frames and notifications of
 any changes to the video format
 

 
*/


public class Decompressor {
  
  /*
    in the end, all of the other errors that can happen here are basically a)fatal
    and b) mean the code is wrong, so we'll jusr scream into the void of the console
    if we meet them, really should replace with logging.
  */
  
  public enum Error {
    case nostart
    case decodeBlockBufferCreate  (OSStatus)
    case decodeBlockBufferReplace (OSStatus)
    case decodeSampleBufferCreate (OSStatus)
    case decodeSession            (OSStatus)
    case sessionCreate            (OSStatus)
    case formatCreate             (OSStatus)
  }
  
  public enum Result {
    case error   ( Decompressor.Error  )
    case format  ( CMFormatDescription )
    case frame   ( CVPixelBuffer )
  }
  
  // as will become clear later, we need these params to create formats
  var sps     : [UInt8] = []
  var pps     : [UInt8] = []
  
  // the decompression that we will use, created later, because we need the above
  var session : VTDecompressionSession? = nil
  
  // vidoe format from stream
  var format : CMFormatDescription? = nil
  
  
  // the output handler callback
  public var handler : ( (Decompressor.Result) -> Void )? = nil
  
  
  
  public init() {} // sigh, just synthesize these, eh?
  
  
  
  
  // annex b start codes
  let start3 = Data([0x00, 0x00, 0x01      ])
  let start4 = Data([0x00, 0x00, 0x00, 0x01])
  
  /*
    where our frames come in
  */
  public func process (_ data: Data ) {
    
    
    /*
      we assume, because that never goes wrong, that our packets have a single NALU
      prefixed with a start code of either 3 or 4 bytes, if this is not the case
      you are going to need to do some preprocessing
    */
    
    func prefix ( _ data: Data ) -> Int? {
      if data.prefix(3) ==  start3 { return 3 }
      if data.prefix(4) ==  start4 { return 4 }
      return nil
    }
    
    guard let offset = prefix( data ) else { handler? ( .error(.nostart) ); return }
    
    
    // read the NALU header type
    let nalu = data[data.startIndex + offset] & 0x1F

    switch nalu {
      
      // pictures, decode 'em
      case 1, 5 : decode(data)
      
      // parameters, make formats with them
      case 7 :
        sps = Array( data[(data.startIndex + 4)...] )
        createVideoFormat()
      
      case 8 :
        pps = Array( data[(data.startIndex + 4)...] )
        createVideoFormat()
      
      
      default : break // shrug
    }
  }
  
  
  /*
    after having extracted the data, lets try and turn into what we want,
    moving pictures, preferably of cats or similar
  */
  func decode( _ frame: Data) {
    
    // if neither of these is set, we do not yet have enough info to start decoding,
    // so we we will just bail
    guard let format = self.format, let session = self.session else { return }
    
    var blockSize  = frame.count
    
    /*
     ok, this is somewhat vexed, first, we have to swap endiannass because network
     the first 4 bytes are the the length and, for reasons, we have to swap it.
     not the other data, mind you, just the length.
     then we paste the rest of the data from the packet/nalu/whatever and we're good to go
    */
    var headerLen  = UInt32(frame.count - 4).byteSwapped // I like big ends and I cannot lie
    let headerData = Data(bytes: &headerLen, count: MemoryLayout<UInt32>.size)
    let frame      = headerData + frame[(frame.startIndex + 4)...]
    
    
    /*
     only, now, also kind of annoyingly, we have to copy this onto the heap
     partly because that data is possibly going out of scope, but mostly
     because VTDecompressionSessionDecodeFrame will call free on it
     
     first, we create the block buffer
    */
    var blockBuffer : CMBlockBuffer? = nil
    
    let bbcresult = CMBlockBufferCreateWithMemoryBlock (
      allocator        : kCFAllocatorDefault,
      memoryBlock      : nil,
      blockLength      : frame.count,
      blockAllocator   : kCFAllocatorDefault,
      customBlockSource: nil,
      offsetToData     : 0,
      dataLength       : frame.count,
      flags            : 0,
      blockBufferOut   : &blockBuffer
    )

    guard let blockBuffer = blockBuffer else {
      print("failed to create block buffer CMBlockBufferCreateWithMemoryBlock \(bbcresult)")
      handler? ( .error(.decodeBlockBufferCreate(bbcresult)) )
      return
    }
    
    /*
      now, we copy the data into it. this feels nicer than just doing a bunch of
      nasty pointer line noise but I doubt it is any faster
    */
    let appendstatus = frame.withUnsafeBytes { ptr in
      CMBlockBufferReplaceDataBytes (
        with                 : ptr.baseAddress!,
        blockBuffer          : blockBuffer,
        offsetIntoDestination: 0,
        dataLength           : frame.count
      )
    }
    
    guard appendstatus == 0 else {
      print("append failed CMBlockBufferReplaceDataBytes \(appendstatus)")
      handler? ( .error (.decodeBlockBufferReplace( appendstatus ) ) )
      return
    }
    
    
    /*
      now we can create the CMSampleBuffer that the decoder needs to see
    */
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
      print("decode : no buffer CMSampleBufferCreate \(sbcresult)")
      handler? ( .error ( .decodeSampleBufferCreate ( sbcresult ) ) )
      return
    }
    
    
    /*
      And now, we can actually call the decompression session, which will in turn
      hit up our callback once it has some actual frames to show.
      Not sure how much differcne the ._EnableAsynchronousDecompression makes,
      but it seems sensible not to be waiting around.
    */
    var infoFlags   = VTDecodeInfoFlags()
    let decodeFlags : VTDecodeFrameFlags = [._EnableAsynchronousDecompression]
    
    VTDecompressionSessionDecodeFrame (
      session,
      sampleBuffer: buffer,
      flags       : decodeFlags,
      frameRefcon : nil,
      infoFlagsOut: &infoFlags
    )
  
  }
  
  
  
  
  /*
    Create the decompression session that we will be using. We need a certain amount of data from
    the stream before we can do this, H264 regularly sends this in the SPS and PPS NALUs
    so we won't call here until we get them, once we do, format will be set but we'll check anyway
   
    Like many of our bits n bobs in here, this somewhat frenzied but also mostly boilerplate
  */
  func createSession() {
    
    guard let format = self.format else {
      print("sesh create: no format")
      return
    }
    
    /*
      First up we create our callback, standard fare here for the old swift/C pointer interop.
      the callback is going to give us an unmanaged pointer for context which we provide it with
      so the first thing to do is unwrap that and get a 'self' reference back then we're just going
      to bounce straight to our swift callback
     
      I would note that in the current configuration, pts (presentation time stamp) is always 0
      because that's a property of the buffer, and AFAICT h264 doesn't carry these.
      AFAIK typically that would be part of the container format, and the container I was working
      from certainly didn't have them. anyhoo...
    */
    let callback: VTDecompressionOutputCallback = { ctxt, _, status, _, imageBuffer, pts, _ in
      
      let mself = Unmanaged<Decompressor>.fromOpaque(ctxt!).takeUnretainedValue()
      
      if let buffer = imageBuffer {
        mself.handler? ( .frame(buffer) )
      }
      else {
        mself.handler? ( .error ( .decodeSession ( status ) ) )
      }
      
    }
    
    /*
     We now set up a call back record which basically our context and our callback,
     never seen it done like this, usually we'd just have two params <shrug>
    */
    var callbackRecord = VTDecompressionOutputCallbackRecord (
        decompressionOutputCallback: callback,
        decompressionOutputRefCon  : UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
    )
    
    
    /*
      alright, some options, we should really make these external, but these are sensible
      defaults and I'm leaving them like this until I know better.
      we will :
          1) enable hardware acceleration (if we have some)
          2) use kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange for our pixel format, mainly
             because it works with the hardware accleration and the preview
    */
    let decoderSpec = [kVTVideoDecoderSpecification_EnableHardwareAcceleratedVideoDecoder : kCFBooleanTrue]
    let buffsepc    = [kCVPixelBufferPixelFormatTypeKey :  kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange as CFNumber]
    
    
    /*
      OK, that's it, let's create the sesh and get cracking
    */
    let status = VTDecompressionSessionCreate (
        allocator              : kCFAllocatorDefault,
        formatDescription      : format,
        decoderSpecification   : decoderSpec as CFDictionary,
        imageBufferAttributes  : buffsepc    as CFDictionary,
        outputCallback         : &callbackRecord,
        decompressionSessionOut: &session
    )
    
    guard status == 0 else {
      print("session creation failed : VTDecompressionSessionCreate \(status)")
      handler? ( .error ( .sessionCreate ( status ) ) )
      return
    }
  }
  
  
  
  
  /*
   Once we have our SPS and PPS NALUs we have enough information to create a format and either
   create our decompression session or restart with a new one
  */
  func createVideoFormat ()  {

    // make sure we have both, I know, this was lazy, we need to rethink this
    if sps.isEmpty || pps.isEmpty {
      print("waiting for sps and pps")
      return
    }
    
    /*
      hold on to all your butts because we are grabbing us some pointers,
      much unsafe, very cool, scuse the formatting, I hate it too
    */
    var format : CMFormatDescription? = nil
    
    // grab us two buffer pointers to the sps and pps
    let status : OSStatus = sps.withUnsafeBufferPointer { p_sps  in
                            pps.withUnsafeBufferPointer { p_ppps in
        
        // but wait, there's more, now we need an array of the actual addresses
        let params = [p_sps.baseAddress!, p_ppps.baseAddress!]
        let sizes  = [p_sps.count, p_ppps.count]
        
        // sometimes swift/c interop is smooth, this is not that, is it?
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
    
    // check that worked (and beleieve me, it often didn't when I was writing this
    guard let format = format else {
      print("failed to create format CMVideoFormatDescriptionCreateFromH264ParameterSets \(status)")
      handler? ( .error ( .formatCreate ( status ) ) )
      return
    }
    
    // set the format on the instance
    self.format = format
    
    /*
      if a session already exists, check if can accept this video format, H264 is quite chatty
      with sps and pps, so mostly, this will will be yes. the sender can however change the
      format so we if it does, we may need to recreate the session with the new format.
      CMFormatDescription is directly equatable, so we could just check if it's different but
     
        https://developer.apple.com/documentation/videotoolbox/vtdecompressionsessioncanacceptformatdescription(_:formatdescription:)
        "Some video decoders can accommodate minor changes in format without needing to be
         completely reset in a new session. Use this function to test whether a
         format change is sufficiently minor.
        "
      
      so we ask.
     
      otherwsie, if the session doesn't exist yet, we can go ahead and create it with the
      format we just recieved
    */
    
    if let session = self.session {
      if VTDecompressionSessionCanAcceptFormatDescription(session, formatDescription: format) == false {
        print("recreate session...")
        self.handler? ( .format(format) )
        createSession()
      }
    }
    else {
      print("create session...")
      self.handler? ( .format(format) )
      createSession()
    }
  }
}
