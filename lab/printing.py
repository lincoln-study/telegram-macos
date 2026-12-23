# The staged client of this check also prints every change of its state, with the time and the idle time of the system
import pathlib, sys

path = pathlib.Path("work/tree/Sources/ClientApp/ClientApp.swift")
text = path.read_text(encoding="utf-8")
old = "        if !options.rest.contains(\"--shot\") { presence.follow() }\n        return try Desktop.run("
if text.count(old) != 1: sys.exit("no place for the print")
new = """        let clock = DateFormatter()
        clock.dateFormat = "HH:mm:ss.SSS"
        let _ = presence.changes.start(next: { FileHandle.standardError.write(Data("\\(clock.string(from: Date())) in use: \\($0), idle \\(String(format: "%.1f", Platform.current.input.idleTime))\\n".utf8)) })
"""
follow, run = old.split("\n")
path.write_text(text.replace(old, follow + "\n" + new + run), encoding="utf-8")
print("the client prints its state")
