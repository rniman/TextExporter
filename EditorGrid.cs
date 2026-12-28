using System;
using System.Collections.Generic;
using System.Drawing;
using System.Linq;
using System.Text.RegularExpressions;
using System.Windows.Forms;

// Keep grid positions stable across filtering. Structural edits rebuild the index;
// individual cell edits only touch the edited row and its old/new ID groups.
public sealed class EditorGrid
{
    public sealed class Issue
    {
        public int? Row;
        public string Field, Message;
        public string Severity = "error";
    }

    private sealed class Entry
    {
        public readonly string Id, Text;
        public readonly bool Empty, NoText;
        public readonly string Key, Error;
        public Entry(DataGridViewRow row)
        {
            Id = Convert.ToString(row.Cells[0].Value);
            Text = Convert.ToString(row.Cells[1].Value);
            NoText = String.IsNullOrWhiteSpace(Text.Replace("\\n", "\n"));
            Empty = NoText && String.IsNullOrWhiteSpace(Id);
            if (Empty) return;
            if (String.IsNullOrWhiteSpace(Id)) Error = "ID가 비어 있습니다.";
            else if (!Regex.IsMatch(Id, @"\A[A-Za-z0-9_-]+\z"))
                Error = "영문, 숫자, 밑줄(_), 하이픈(-)만 사용할 수 있습니다.";
            else if (Regex.IsMatch(Id.ToUpperInvariant(), @"\A(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])\z"))
                Error = "Windows에서 파일명으로 사용할 수 없는 예약어입니다.";
            else Key = Id;
        }
    }

    private readonly DataGridView grid;
    private readonly List<Entry> rows = new List<Entry>();
    private readonly Dictionary<string, SortedSet<int>> ids =
        new Dictionary<string, SortedSet<int>>(StringComparer.OrdinalIgnoreCase);
    private readonly SortedDictionary<int, List<Issue>> errors = new SortedDictionary<int, List<Issue>>();
    private Entry[] saved = new Entry[0];
    private readonly HashSet<int> modified = new HashSet<int>();
    public bool Modified { get { return saved.Length != rows.Count || modified.Count != 0; } }
    public int Count { get; private set; }
    public HashSet<int> ErrorRows { get { return new HashSet<int>(errors.Keys); } }
    public Issue[] Issues
    {
        get
        {
            if (Count == 0)
                return new[] { new Issue { Field = "id", Message = "ID와 문장을 한 행 이상 입력하세요." } };
            return errors.Values.SelectMany(list => list).ToArray();
        }
    }

    public EditorGrid(DataGridView grid) { this.grid = grid; }
    private Color invalidColor = Color.MistyRose, duplicateColor = Color.LightSalmon;

    public void SetIssueColors(Color invalid, Color duplicate)
    {
        invalidColor = invalid;
        duplicateColor = duplicate;
        foreach (int index in errors.Keys.ToArray()) Check(index);
    }

    public void MarkSaved()
    {
        saved = rows.ToArray();
        modified.Clear();
    }

    private void Index(int index)
    {
        var entry = new Entry(grid.Rows[index]);
        if (index == rows.Count) rows.Add(entry);
        else rows[index] = entry;
        if (index >= saved.Length || saved[index].Id != entry.Id || saved[index].Text != entry.Text)
            modified.Add(index);
        else modified.Remove(index);
        if (!entry.Empty) Count++;
        if (entry.Key == null) return;
        SortedSet<int> group;
        if (!ids.TryGetValue(entry.Key, out group)) ids.Add(entry.Key, group = new SortedSet<int>());
        group.Add(index);
    }

    public void Validate(int index)
    {
        int size = grid.Rows.Count - (grid.NewRowIndex >= 0 ? 1 : 0);
        if (index < 0 || index >= size || size != rows.Count)
        {
            ids.Clear();
            errors.Clear();
            rows.Clear();
            modified.Clear();
            Count = 0;
            for (int i = 0; i < size; i++)
            {
                grid.Rows[i].HeaderCell.Value = (i + 1).ToString();
                Index(i);
            }
            for (int i = 0; i < size; i++) Check(i);
            return;
        }

        Entry old = rows[index];
        if (!old.Empty) Count--;
        SortedSet<int> previous = null;
        if (old.Key != null)
        {
            previous = ids[old.Key];
            previous.Remove(index);
            if (previous.Count == 0) ids.Remove(old.Key);
        }
        Index(index);
        string key = rows[index].Key;
        if (!String.Equals(old.Key, key, StringComparison.OrdinalIgnoreCase))
        {
            if (previous != null) foreach (int other in previous) Check(other);
            if (key != null) foreach (int other in ids[key]) if (other != index) Check(other);
        }
        Check(index);
    }

    private void Check(int index)
    {
        errors.Remove(index);
        Entry entry = rows[index];
        string message = entry.Error;
        bool duplicate = entry.Key != null && ids[entry.Key].Count > 1;
        if (duplicate)
        {
            var group = ids[entry.Key];
            int other = group.Min == index ? group.Max : group.Min;
            message = (other + 1) + "행과 ID가 중복됩니다. 대소문자를 구분하지 않습니다.";
        }
        SetIssue(index, 0, message, duplicate ? duplicateColor : invalidColor);
        SetIssue(index, 1, !entry.Empty && entry.NoText ? "문장이 비어 있습니다." : null, invalidColor);
    }

    private void SetIssue(int index, int column, string message, Color color)
    {
        var cell = grid.Rows[index].Cells[column];
        if (message == null && String.IsNullOrEmpty(cell.ToolTipText)) return;
        cell.Style.BackColor = message == null ? Color.Empty : color;
        cell.ToolTipText = message ?? "";
        if (message == null) return;
        List<Issue> list;
        if (!errors.TryGetValue(index, out list)) errors.Add(index, list = new List<Issue>());
        list.Add(new Issue { Row = index + 1, Field = cell.OwningColumn.Name, Message = message });
    }

    public int Filter(string query, HashSet<int> errorsOnly)
    {
        int count = 0;
        DataGridViewRow first = null;
        for (int i = 0; i < rows.Count; i++)
        {
            Entry entry = rows[i];
            var row = grid.Rows[i];
            bool visible = (errorsOnly == null || errorsOnly.Contains(i)) &&
                (query.Length == 0 || entry.Id.IndexOf(query, StringComparison.OrdinalIgnoreCase) >= 0 ||
                 entry.Text.IndexOf(query, StringComparison.OrdinalIgnoreCase) >= 0);
            if (visible)
            {
                count++;
                if (first == null) first = row;
            }
            else if (row.Selected) row.Selected = false;
            if (row.Visible != visible) row.Visible = visible;
        }
        if (first != null && (grid.CurrentRow == null || !grid.CurrentRow.Visible))
            grid.CurrentCell = first.Cells[0];
        return count;
    }
}
