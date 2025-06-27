
import Foundation
import CoreMedia

/*
  Wraps a compressor and a file writer to deliver compressed output,
  needs some work
*/

public class OutputCompressor {
  
  let compressor : Compressor
  let writer     : FileWriter
  let fps        : Int32
  var frame      : Int64 = 0
  
  
  public init (url: URL, width: Int32, height: Int32, fps: Int32) throws {
    
    self.fps = fps
    
    // TODO: this is kinda ugly, TBH, probably wants to be handled outside
    try? FileManager.default.removeItem(at: url)
    
    self.writer     = try FileWriter(outputURL: url)
    self.compressor =     Compressor(width: width, height: height, realtime: false)
    
    self.compressor.handler = { [self] result in
      switch result {
        case .failure(let fail)   : print (fail)
        case .success(let buffer) : writer.append ( buffer )
      }
      
    }
  }
  
  // If you don't know or care what the PTS is, use this
  public func enqueue ( pixbuff: CVPixelBuffer ) {
    
    let pts = CMTime ( value: frame, timescale: fps )
    
    compressor.encode ( pixelBuffer: pixbuff, pts: pts )
    frame += 1
  }
  
  // otherwise BYOPTS if you already generated one, e.g for preview
  public func enqueue ( pixbuff: CVPixelBuffer, pts: CMTime ) {
    compressor.encode ( pixelBuffer: pixbuff, pts: pts )
  }
  
  // MARK: pass thru,
  
  public var isReady : Bool { writer.isStarted }
  
  public func start() {
    writer.startWriting(at: .zero)
  }
  
  public func finish( _ completion: @escaping () -> Void ) {
    compressor.finish()
    writer.finish(completion: completion)
  }
  
  
  
  

  
}
