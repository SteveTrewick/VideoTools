
import Foundation
import CoreMedia

// TODO: untangle the writer and the compressor


//TODO: this needs some params innit? FPS for one

public class OutputCompressor {
  
  let compressor : Compressor
  let writer     : FileWriter
  

  var frame : Int64 = 0
  
  public init (url: URL, width: Int, height: Int) throws {
    
    try? FileManager.default.removeItem(at: url)
    
    writer     = try FileWriter(outputURL: url, width: width, height: height)
    compressor = Compressor(width: Int32(width), height: Int32(height))
    
    compressor.handler = { [self] buffer in
      writer.append ( buffer )
    }
  }
  
  // MARK: pass thru,
  
  public func start() {
    writer.startWriting(at: .zero)
  }
  
  public func finish( _ completion: @escaping () -> Void ) {
    compressor.finish()
    writer.finish(completion: completion)
  }
  
  public var isReady : Bool { writer.isStarted }
  
  public func enqueue ( pixbuff: CVPixelBuffer ) {
    let pts = CMTime ( value: frame, timescale: 30 )
    compressor.encode ( pixelBuffer: pixbuff, presentationTimeStamp: pts )
    frame += 1
  }
  
}
