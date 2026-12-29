using System;
using System.Collections.Generic;
using System.Text;

// Excel's plain-text clipboard format uses tabs between cells and CSV-style
// quoting for embedded tabs, quotes and newlines. Keep blank rows and spaces.
public static class Spreadsheet
{
    public static string[][] Parse(string text)
    {
        var rows = new List<string[]>();
        var cells = new List<string>();
        var value = new StringBuilder();
        bool quoted = false, closed = false;
        for (int i = 0; i <= text.Length; i++)
        {
            bool end = i == text.Length;
            char c = end ? '\0' : text[i];
            if (quoted)
            {
                if (end) throw new FormatException("닫히지 않은 따옴표가 있습니다.");
                if (c != '"') value.Append(c);
                else if (i + 1 < text.Length && text[i + 1] == '"') { value.Append('"'); i++; }
                else { quoted = false; closed = true; }
            }
            else if (end || c == '\t' || c == '\r' || c == '\n')
            {
                if (end && cells.Count == 0 && value.Length == 0 && !closed) break;
                cells.Add(value.ToString());
                value.Clear();
                closed = false;
                if (cells.Count > 2) throw new FormatException("한 번에 ID와 문장, 최대 두 열만 붙여넣을 수 있습니다.");
                if (c == '\t') continue;
                if (c == '\r' && i + 1 < text.Length && text[i + 1] == '\n') i++;
                rows.Add(cells.ToArray());
                cells.Clear();
            }
            else if (closed) throw new FormatException("닫는 따옴표 뒤의 구분자를 확인하세요.");
            else if (c == '"' && value.Length == 0) quoted = true;
            else value.Append(c);
        }
        return rows.ToArray();
    }
}
