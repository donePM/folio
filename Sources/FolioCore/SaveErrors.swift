import Foundation

public enum SaveErrors {
    /// Errors an in-place write cannot fix and would make worse (it truncates the file first), checked down the underlying-error chain.
    public static func forbidsInPlaceWrite(_ error: Error) -> Bool {
        let ns = error as NSError
        switch (ns.domain, ns.code) {
        case (NSCocoaErrorDomain, CocoaError.fileWriteOutOfSpace.rawValue),
             (NSCocoaErrorDomain, CocoaError.fileWriteVolumeReadOnly.rawValue),
             (NSCocoaErrorDomain, CocoaError.fileWriteNoPermission.rawValue),
             (NSPOSIXErrorDomain, Int(ENOSPC)), (NSPOSIXErrorDomain, Int(EDQUOT)),
             (NSPOSIXErrorDomain, Int(EROFS)), (NSPOSIXErrorDomain, Int(EACCES)):
            return true
        default:
            return (ns.userInfo[NSUnderlyingErrorKey] as? Error).map(forbidsInPlaceWrite) ?? false
        }
    }
}
