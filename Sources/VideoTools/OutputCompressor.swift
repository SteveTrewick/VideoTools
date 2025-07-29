
import Foundation
import CoreMedia

/*
  Wraps a compressor and a file writer to deliver compressed output,
  needs some work
*/

public class OutputCompressor {
  
  public enum Error : Swift.Error {
    case createFileNotCalled
    case compressorError ( OSStatus )
  }
  
  let compressor : Compressor
  var writer     : FileWriter?
  let fps        : Int32
  var frame      : Int64 = 0
  
  var error: Error? = nil
  
  let errq = DispatchQueue(label: "VideoTools.OuputCompressor.errorQ")
  
  public init ( width: Int32, height: Int32, fps: Int32 ) {
    
    func repackage( _ error: Compressor.Error ) -> Error {
      switch error {
        case .compressor ( let status ): return .compressorError ( status )
      }
    }
    
    self.fps        = fps
    self.compressor = Compressor ( width: width, height: height, realtime: false )
    
    self.compressor.handler = { [self] result in
      switch result {
        case .failure ( let error ) : errq.async { self.error = repackage ( error ) }
        case .success ( let buffer) : writer?.append ( buffer )
      }
    }
    
  }
  
  public func createFile ( url: URL, overwrite: Bool = false ) throws {
    
    if overwrite {
      try FileManager.default.removeItem ( at: url )
    }
    self.writer = try FileWriter ( outputURL: url )
  }
  
  
  // If you don't know or care what the PTS is, use this
 
  public func enqueue ( pixbuff: CVPixelBuffer ) throws {
    
    let pts = CMTime ( value: frame, timescale: fps )
    
    try enqueue ( pixbuff: pixbuff, pts: pts )
    
    frame += 1
  }
  
  
  // otherwise BYOPTS if you already generated one, e.g for preview
  
  public func enqueue ( pixbuff: CVPixelBuffer, pts: CMTime ) throws {
    
    compressor.encode ( pixelBuffer: pixbuff, pts: pts )
    
    try errq.sync {
      if let error = self.error { throw error }
    }
  }
  
  
  
  // MARK: pass thru,
  
  public var isReady : Bool { writer?.isStarted ?? false }
  
  
  public func start() throws {
    
    if let writer = writer { writer.startWriting(at: .zero)  }
    else                   { throw Error.createFileNotCalled }
  }
  
  
  public func finish( _ completion: @escaping () -> Void ) {
    compressor.finish()
    writer?.finish ( completion: completion) 
  }
  
  
  
  

  
}
