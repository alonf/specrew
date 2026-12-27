// Takes the place of codex, copilot and gh in a walk. It writes down what was asked, refuses, and starts nothing.
// project.py compiles it once into the run root, and copies it under each name.
using System;
using System.Diagnostics;
using System.IO;
using System.Text;
using System.Threading;

static class StandIn
{
    static string Quote(string text)
    {
        var json = new StringBuilder("\"");
        foreach (char c in text)
        {
            if (c == '"' || c == '\\') json.Append('\\').Append(c);
            else if (c < ' ' || c > '~') json.AppendFormat("\\u{0:x4}", (int)c);
            else json.Append(c);
        }
        return json.Append('"').ToString();
    }

    static int Main(string[] arguments)
    {
        string self = Process.GetCurrentProcess().MainModule.FileName;
        string name = Path.GetFileNameWithoutExtension(self).ToLowerInvariant();
        string line = "{\"time\": " + Quote(DateTime.UtcNow.ToString("yyyy-MM-ddTHH:mm:ss.fffZ")) + ", \"program\": " + Quote(name)
            + ", \"arguments\": [" + string.Join(", ", Array.ConvertAll(arguments, Quote)) + "]}\n";
        byte[] bytes = Encoding.ASCII.GetBytes(line);
        string record = Path.Combine(Path.GetDirectoryName(self), "asked.jsonl");
        Console.Error.WriteLine(name + " is blocked in this walk. Nothing was started.");
        for (int attempt = 0; ; attempt++)
        {
            try
            {
                using (var file = new FileStream(record, FileMode.Append, FileAccess.Write, FileShare.Read)) file.Write(bytes, 0, bytes.Length);
                return 1;
            }
            catch (IOException)  // another stand-in is writing
            {
                if (attempt == 200) throw;
                Thread.Sleep(25);
            }
        }
    }
}
