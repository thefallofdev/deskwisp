import AppKit

enum ScreenshotClipboard {
    // Pass only the exact saved URL. AppKit in Apple's script host publishes a
    // pasteable image, including for HEIC and PDF, and exits after the handoff.
    private static let copyImage = """
        ObjC.import('AppKit');
        function run(args) {
            const image = $.NSImage.alloc.initWithContentsOfURL($.NSURL.fileURLWithPath(args[0]));
            if (!image.isValid) throw Error('Image unavailable');
            const board = $.NSPasteboard.pasteboardWithName(args[1]);
            if (Number(board.changeCount) !== Number(args[2])) throw Error('Clipboard changed');
            board.clearContents;
            if (!board.writeObjects($.NSArray.arrayWithObject(image))) throw Error('Copy failed');
        }
        """

    static func process(for fileURL: URL, board: NSPasteboard.Name, changeCount: Int) -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-l", "JavaScript", "-e", copyImage, fileURL.path, board.rawValue, String(changeCount)]
        return process
    }
}
