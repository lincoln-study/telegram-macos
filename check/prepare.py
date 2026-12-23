"""prepare.py TREE: an album and a Unicode file name in the made-up chats"""
import pathlib, sys

tree = pathlib.Path(sys.argv[1])
sources = tree / "Sources"


def change(name, *pairs):
    file = sources / name
    text = file.read_bytes().decode("utf-8").replace("\r\n", "\n")
    for old, new in pairs:
        assert text.count(old) == 1, (name, text.count(old), old[:90])
        text = text.replace(old, new)
    file.write_bytes(text.encode("utf-8"))


change("ClientApp/ClientSampleChannels.swift",
       ("id: id), customStableId: nil, globallyUniqueId: nil, groupingKey: nil, threadId: nil, timestamp: now - Int32(post.minutes) * 60,",
        "id: id), customStableId: nil, globallyUniqueId: nil, groupingKey: peer == diary.id && (18_000 ..< 25_000).contains(post.minutes) ? 77 : nil, threadId: nil, timestamp: now - Int32(peer == diary.id && (18_000 ..< 25_000).contains(post.minutes) ? 18_900 : post.minutes) * 60,"),
       ("(15_900, diary.id, .text(", "(10_900, diary.id, .text("))
change("ClientApp/ClientSample.swift",
       ("mimeType: type, size: size, attributes: [.FileName(fileName: name)], alternativeRepresentations: [])",
        "mimeType: type, size: size, attributes: [.FileName(fileName: id == 9014 ? \"notes 100% of %OS% \\u{43F}\\u{440}\\u{438}\\u{432}\\u{435}\\u{442} \\u{1F381}.txt\" : name)], alternativeRepresentations: [])"))
print("the sample has an album and a Unicode name")
