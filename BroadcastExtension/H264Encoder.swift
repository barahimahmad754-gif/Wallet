import Foundation
import VideoToolbox
import CoreMedia

/// ترميز H.264 بالعتاد (VideoToolbox) بأقل تأخير.
final class H264Encoder {
    var onPacket: ((Packet, Data) -> Void)?

    private var session: VTCompressionSession?
    private var width: Int32 = 0
    private var height: Int32 = 0
    private var quality: Quality = .balanced
    private var forceKeyframe = true

    func setQuality(_ q: Quality) {
        quality = q
        invalidate()          // تُعاد التهيئة مع الإطار القادم
    }

    func requestKeyframe() { forceKeyframe = true }

    func invalidate() {
        if let session {
            VTCompressionSessionCompleteFrames(session, untilPresentationTimeStamp: .invalid)
            VTCompressionSessionInvalidate(session)
        }
        session = nil
        forceKeyframe = true
    }

    func encode(_ pixelBuffer: CVPixelBuffer, pts: CMTime) {
        let w = Int32(CVPixelBufferGetWidth(pixelBuffer))
        let h = Int32(CVPixelBufferGetHeight(pixelBuffer))
        if session == nil || w != width || h != height {
            invalidate()
            guard setup(width: w, height: h) else { return }
        }
        guard let session else { return }

        var props: CFDictionary?
        if forceKeyframe {
            props = [kVTEncodeFrameOptionKey_ForceKeyFrame: kCFBooleanTrue!] as CFDictionary
            forceKeyframe = false
        }
        VTCompressionSessionEncodeFrame(session, imageBuffer: pixelBuffer,
                                        presentationTimeStamp: pts, duration: .invalid,
                                        frameProperties: props, infoFlagsOut: nil) { [weak self] status, _, sample in
            guard status == noErr, let sample else { return }
            self?.handle(sample)
        }
    }

    private func setup(width: Int32, height: Int32) -> Bool {
        var newSession: VTCompressionSession?
        let status = VTCompressionSessionCreate(
            allocator: nil, width: width, height: height, codecType: kCMVideoCodecType_H264,
            encoderSpecification: nil, imageBufferAttributes: nil, compressedDataAllocator: nil,
            outputCallback: nil, refcon: nil, compressionSessionOut: &newSession)
        guard status == noErr, let newSession else { return false }

        func set(_ key: CFString, _ value: CFTypeRef) {
            VTSessionSetProperty(newSession, key: key, value: value)
        }
        set(kVTCompressionPropertyKey_RealTime, kCFBooleanTrue)
        set(kVTCompressionPropertyKey_AllowFrameReordering, kCFBooleanFalse)
        set(kVTCompressionPropertyKey_ProfileLevel, kVTProfileLevel_H264_High_AutoLevel)
        set(kVTCompressionPropertyKey_AverageBitRate, quality.bitrate as CFNumber)
        set(kVTCompressionPropertyKey_ExpectedFrameRate, quality.fps as CFNumber)
        set(kVTCompressionPropertyKey_MaxKeyFrameInterval, (quality.fps * 2) as CFNumber)
        set(kVTCompressionPropertyKey_MaxKeyFrameIntervalDuration, 2 as CFNumber)
        let bytesPerSecondCap = quality.bitrate / 8 * 3 / 2
        set(kVTCompressionPropertyKey_DataRateLimits, [bytesPerSecondCap, 1] as CFArray)
        VTCompressionSessionPrepareToEncodeFrames(newSession)

        session = newSession
        self.width = width
        self.height = height
        forceKeyframe = true
        return true
    }

    private func handle(_ sample: CMSampleBuffer) {
        var isKeyframe = true
        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false)
            as? [[CFString: Any]], let first = attachments.first,
           first[kCMSampleAttachmentKey_NotSync] as? Bool == true {
            isKeyframe = false
        }

        if isKeyframe, let format = CMSampleBufferGetFormatDescription(sample) {
            for (index, type) in [(0, Packet.sps), (1, Packet.pps)] {
                var pointer: UnsafePointer<UInt8>?
                var size = 0
                if CMVideoFormatDescriptionGetH264ParameterSetAtIndex(
                    format, parameterSetIndex: index, parameterSetPointerOut: &pointer,
                    parameterSetSizeOut: &size, parameterSetCountOut: nil,
                    nalUnitHeaderLengthOut: nil) == noErr, let pointer {
                    onPacket?(type, Data(bytes: pointer, count: size))
                }
            }
        }

        guard let block = CMSampleBufferGetDataBuffer(sample) else { return }
        let length = CMBlockBufferGetDataLength(block)
        var data = Data(count: length)
        let ok = data.withUnsafeMutableBytes { raw -> Bool in
            guard let base = raw.baseAddress else { return false }
            return CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length,
                                              destination: base) == kCMBlockBufferNoErr
        }
        if ok { onPacket?(.frame, data) }
    }
}
