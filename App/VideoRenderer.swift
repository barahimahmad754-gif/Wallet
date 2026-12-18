import AVFoundation
import UIKit

/// يفك ترميز H.264 بالعتاد ويعرضه مباشرة بأقل تأخير.
final class VideoRenderer {
    let layer = AVSampleBufferDisplayLayer()

    var sps: Data? { didSet { formatDirty = true } }
    var pps: Data? { didSet { formatDirty = true } }

    var paused = false
    private var format: CMVideoFormatDescription?
    private var formatDirty = true

    init() {
        layer.videoGravity = .resizeAspect
        layer.backgroundColor = UIColor.black.cgColor
    }

    func reset() {
        format = nil
        formatDirty = true
        DispatchQueue.main.async { self.layer.flushAndRemoveImage() }
    }

    /// يرجّع false إذا احتجنا إطار كامل من المرسِل.
    @discardableResult
    func enqueue(_ frame: Data) -> Bool {
        if formatDirty { rebuildFormat() }
        guard let format else { return false }
        if paused { return true }

        var block: CMBlockBuffer?
        guard CMBlockBufferCreateWithMemoryBlock(
            allocator: kCFAllocatorDefault, memoryBlock: nil, blockLength: frame.count,
            blockAllocator: kCFAllocatorDefault, customBlockSource: nil, offsetToData: 0,
            dataLength: frame.count, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block) == kCMBlockBufferNoErr,
              let block else { return true }
        let copied = frame.withUnsafeBytes { raw -> Bool in
            guard let base = raw.baseAddress else { return false }
            return CMBlockBufferReplaceDataBytes(with: base, blockBuffer: block,
                                                 offsetIntoDestination: 0,
                                                 dataLength: frame.count) == kCMBlockBufferNoErr
        }
        guard copied else { return true }

        var sample: CMSampleBuffer?
        var size = frame.count
        guard CMSampleBufferCreateReady(
            allocator: kCFAllocatorDefault, dataBuffer: block, formatDescription: format,
            sampleCount: 1, sampleTimingEntryCount: 0, sampleTimingArray: nil,
            sampleSizeEntryCount: 1, sampleSizeArray: &size, sampleBufferOut: &sample) == noErr,
              let sample else { return true }

        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true),
           CFArrayGetCount(attachments) > 0 {
            let dict = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(dict,
                                 Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                                 Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
        }

        var needsKeyframe = false
        DispatchQueue.main.sync {
            if self.layer.status == .failed {
                self.layer.flush()
                needsKeyframe = true
            }
            self.layer.enqueue(sample)
        }
        return !needsKeyframe
    }

    private func rebuildFormat() {
        guard let sps, let pps else { return }
        formatDirty = false
        var newFormat: CMVideoFormatDescription?
        sps.withUnsafeBytes { spsRaw in
            pps.withUnsafeBytes { ppsRaw in
                guard let s = spsRaw.bindMemory(to: UInt8.self).baseAddress,
                      let p = ppsRaw.bindMemory(to: UInt8.self).baseAddress else { return }
                let pointers = [s, p]
                let sizes = [sps.count, pps.count]
                CMVideoFormatDescriptionCreateFromH264ParameterSets(
                    allocator: kCFAllocatorDefault, parameterSetCount: 2,
                    parameterSetPointers: pointers, parameterSetSizes: sizes,
                    nalUnitHeaderLength: 4, formatDescriptionOut: &newFormat)
            }
        }
        format = newFormat
    }
}
