"""Synthetic MCP transport and file-scope tests. No network or personal documents."""
import json
from pathlib import Path
import os
import subprocess
import tempfile
import unittest

HELPER = Path(__file__).parent / "Screen Chat.app/Contents/MacOS/ScreenFiles"


def minimal_pdf():
    stream = b"BT /F1 14 Tf 50 750 Td (Synthetic PDF text) Tj ET"
    objects = [b"<< /Type /Catalog /Pages 2 0 R >>", b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
               b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>",
               b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
               b"<< /Length " + str(len(stream)).encode() + b" >>\nstream\n" + stream + b"\nendstream"]
    data = b"%PDF-1.4\n"
    offsets = []
    for i, obj in enumerate(objects, 1):
        offsets.append(len(data))
        data += str(i).encode() + b" 0 obj\n" + obj + b"\nendobj\n"
    xref = len(data)
    data += b"xref\n0 6\n0000000000 65535 f \n"
    data += b"".join(f"{offset:010d} 00000 n \n".encode() for offset in offsets)
    return data + f"trailer\n<< /Size 6 /Root 1 0 R >>\nstartxref\n{xref}\n%%EOF".encode()


class FileToolsTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="screen-chat-files-test-")
        self.base = Path(self.temporary.name)
        self.root = self.base / 'Freigabe "ü"'
        self.root.mkdir()
        (self.root / "notiz.txt").write_text("A🐉B\nBudget beträgt 42 Euro.")
        (self.root / "empty.txt").write_text("")
        (self.root / "test.pdf").write_bytes(minimal_pdf())
        (self.base / "outside.txt").write_text("Outside scope")
        (self.root / "escape.txt").symlink_to(self.base / "outside.txt")
        (self.root / "escape-dir").symlink_to(self.base, target_is_directory=True)
        os.mkfifo(self.root / "special")

    def tearDown(self):
        self.temporary.cleanup()

    def call(self, name, args):
        requests = [{"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": "2025-06-18"}},
                    {"jsonrpc": "2.0", "method": "notifications/initialized"},
                    {"jsonrpc": "2.0", "id": 2, "method": "tools/call", "params": {"name": name, "arguments": args}}]
        process = subprocess.run([str(HELPER), str(self.root)], input="\n".join(json.dumps(x) for x in requests) + "\n",
                                 text=True, capture_output=True, timeout=10, check=True)
        replies = [json.loads(line) for line in process.stdout.splitlines()]
        self.assertEqual(len(replies), 2)
        self.assertEqual(replies[0]["result"]["protocolVersion"], "2025-06-18")
        return replies[1]["result"]

    def decoded(self, name, args):
        reply = self.call(name, args)
        self.assertFalse(reply["isError"], reply)
        return json.loads(reply["content"][0]["text"])

    def test_read_and_unicode_pagination(self):
        value = self.decoded("read_file", {"path": "notiz.txt", "offset": 1, "limit": 1})
        self.assertEqual(value["text"], "🐉")
        self.assertEqual(value["next_offset"], 2)
        self.assertEqual(self.decoded("read_file", {"path": "empty.txt"})["text"], "")
        self.assertIn("Budget", self.decoded("read_file", {"path": str(self.root / "notiz.txt")})["text"])

    def test_denies_escapes_symlinks_and_special_files(self):
        for path in ("../outside.txt", str(self.base / "outside.txt"), "escape.txt", "escape-dir/outside.txt", "special", "."):
            with self.subTest(path=path):
                self.assertTrue(self.call("read_file", {"path": path})["isError"])
        self.assertTrue(self.call("list_files", {"path": "escape-dir"})["isError"])

    def test_list_search_and_no_writes(self):
        listed = self.decoded("list_files", {})
        self.assertIn("notiz.txt", [entry["path"] for entry in listed["entries"]])
        self.assertNotIn("escape.txt", [entry["path"] for entry in listed["entries"]])
        found = self.decoded("search_files", {"query": "BUDGET", "mode": "content"})
        self.assertEqual(found["matches"][0]["path"], "notiz.txt")
        found = self.decoded("search_files", {"query": "notiz", "mode": "name"})
        self.assertEqual(found["matches"][0]["path"], "notiz.txt")
        self.assertTrue(self.call("write_file", {"path": "notiz.txt"})["isError"])
        self.assertTrue((self.root / "notiz.txt").read_text().startswith("A🐉B"))

    def test_pdf_and_limits(self):
        value = self.decoded("read_file", {"path": "test.pdf"})
        self.assertIn("Synthetic PDF text", value["text"])
        self.assertEqual(value["total_pages"], 1)
        (self.root / "large.txt").write_bytes(b"a" * (1024 * 1024 + 1))
        (self.root / "binary.bin").write_bytes(b"\x00\xff")
        self.assertTrue(self.call("read_file", {"path": "large.txt"})["isError"])
        self.assertTrue(self.call("read_file", {"path": "binary.bin"})["isError"])


if __name__ == "__main__":
    unittest.main()
