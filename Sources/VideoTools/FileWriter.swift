import Foundation
import AVFoundation


/*
  wrap around an AVAssetWriter, hook in a AVAssetWriterInput,
  fling samplebuffers at it, job done really.
*/

public class FileWriter {
    
    private var assetWriter: AVAssetWriter!
    private var videoInput : AVAssetWriterInput!
    public  var isStarted  = false

  
    public init ( outputURL: URL ) throws {
        assetWriter = try AVAssetWriter      ( outputURL: outputURL, fileType: .mov   )
        videoInput  =     AVAssetWriterInput ( mediaType: .video, outputSettings: nil )
        videoInput.expectsMediaDataInRealTime = false
        assetWriter.add ( videoInput )
    }

  
    public func startWriting ( at time: CMTime ) {
        assetWriter.startWriting()
        assetWriter.startSession ( atSourceTime: time )
        isStarted = true
    }

  
    public func append ( _ sampleBuffer: CMSampleBuffer ) {
        guard videoInput.isReadyForMoreMediaData else { return }
        videoInput.append ( sampleBuffer )
    }

  
    public func finish ( completion: @escaping () -> Void ) {
        videoInput.markAsFinished()
        assetWriter.finishWriting {
            completion()
        }
    }
}
