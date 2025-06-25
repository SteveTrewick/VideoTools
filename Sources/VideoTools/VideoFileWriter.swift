import Foundation
import AVFoundation

public class VideoFileWriter {
    
    private var assetWriter: AVAssetWriter!
    private var videoInput : AVAssetWriterInput!
    public  var isStarted  = false

    public init(outputURL: URL, width: Int, height: Int) throws {
        assetWriter = try AVAssetWriter(outputURL: outputURL, fileType: .mov)
        videoInput  = AVAssetWriterInput(mediaType: .video, outputSettings: nil)
        videoInput.expectsMediaDataInRealTime = true

        guard assetWriter.canAdd(videoInput) else {
            throw NSError(domain: "VideoWriter", code: -1, userInfo: [NSLocalizedDescriptionKey: "Can't add video input"])
        }

        assetWriter.add(videoInput)
    }

  
    public func startWriting(at time: CMTime) {
        assetWriter.startWriting()
        assetWriter.startSession(atSourceTime: time)
        isStarted = true
    }

  
    public func append(_ sampleBuffer: CMSampleBuffer) {
        guard videoInput.isReadyForMoreMediaData else { return }
        videoInput.append(sampleBuffer)
    }

  
    public func finish(completion: @escaping () -> Void) {
        videoInput.markAsFinished()
        assetWriter.finishWriting {
            completion()
        }
    }
}
