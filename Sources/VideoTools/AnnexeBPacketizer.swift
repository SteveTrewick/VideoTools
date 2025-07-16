
import Foundation
import CoreMedia

/*
 
 Well, I guess if we have some compressed video, we should really be able to fling
 it into a network connection.
 
 TBQHWY fam I really didn't want to do this one, but the package is incomplete without it,
 and it actually turns out to be a bit easier than I thought
 
 Our compressor is OK for writing files, which is what I primarily want it for, but our
 CMSampleBuffers are AVVC encoded and an H264 elementary stream is Annex B encoded
 
 Also, each buffer may contain multiple NALUs and we'll need to seperate them out.
 
 This is, incidentally, the reverse of the process in the decompressor where we strip
 off the first 4 bytes (Annex B start code 0x00 0x00 0x00 0x01) and replace it with
 the (big ended) NALU length (ths converting it to AVVC format)

 So, we need to :
   1) parse out the bytes for the individual NALUs (if there are multiple)
   2) replace the 4 byte length with NALU start code
   3) introspect the buffer's meta to see if we need to send any SPS or PPS NALUS
      (we should do this every key frame (I frame), so we need to check that also)
   4) if so generate and prepend them to the data buffers
 
   5) possibly figure out what's going on with NALU type 6 which is supposedly
      deprecated but is definitely being emitted by the VToolbox compressor
   
*/


public struct AnnexeBPacketizer {

  public init() { } // FTLOG just synthesize these like structs. PLS!

  // split the data up in to individual NALUs/packets
  // and also remove the AVVC length headers
  
  func split ( data: Data ) -> [Data] {
    
    var packets : [Data] = []
    var idx = 0
    
    while idx < data.count {
      let packlen   = Int( data[idx..<(idx + 4)].withUnsafeBytes { $0.load(as: UInt32.self).byteSwapped } )
      let packstart = idx + 4
      let packet     = Data( data [ packstart..<(packstart + packlen) ] )
      
      packets.append( packet )
      idx += Int(packlen) + 4
    }
    
    return packets
  }
  
  
  // get a pointer the underlying data in the sample buffer
  
  func getblock ( from buffer: CMSampleBuffer ) -> (bytes: UnsafeMutablePointer<Int8>, len: Int)? {
    
    guard let dataBuffer = CMSampleBufferGetDataBuffer( buffer ) else { return nil }
      
    var length = 0
    var dataPointer: UnsafeMutablePointer<Int8>?
    
    let status = CMBlockBufferGetDataPointer (
        dataBuffer,
        atOffset         : 0,
        lengthAtOffsetOut: nil,
        totalLengthOut   : &length,
        dataPointerOut   : &dataPointer
    )
    
    guard let bytes = dataPointer, status == noErr else { return nil }
    
    return (bytes, length)
  }
  
  
  
  public func packetize ( _ buffer: CMSampleBuffer ) -> [Data]? {
    
    guard let blockbuff = getblock ( from: buffer ) else { return nil }
    
    let start = Data ( [0x00, 0x00, 0x00, 0x01] )  // Annexe B start code
    var anxbs : [Data] = []
    
    let data    = Data  ( bytes: blockbuff.bytes, count: blockbuff.len )
    let packets = split ( data: data )

    
    for packet in packets {
      
      // if this is a keyframe (nalu packet code == 5)
      if packet [ packet.startIndex ] & 0x1f == 5 {
        
        // extract the SPS and PPS parameter sets
        if let formatDesc = buffer.formatDescription {
          formatDesc.parameterSets.forEach { param in  // luckily typealias CMFormatDescription.ParameterSetCollection.Element == Data
            anxbs += [start + param]
          }
        }
        // NB that in the keyframe buffers we also get a NALU type 6, which is a weird SEI
        // message packet but it ony contains a UUID which is not much use to anyone.
        // Most decodres will (allegedly) just ignore it so eh, we'll leave it in.
        // just in case.
      }
      anxbs += [start + packet]
    }
    
    return anxbs
    
  }
}
