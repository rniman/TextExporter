from __future__ import annotations

import hashlib
import json
import math
import os
import re
import shutil
import stat
import tempfile
import unicodedata
from dataclasses import dataclass
from pathlib import Path

from PIL import Image, ImageChops, ImageColor, ImageDraw, ImageFilter, ImageFont


ID_PATTERN = re.compile(r"^[A-Za-z0-9_-]+$")
WINDOWS_RESERVED_NAMES = {
    "CON",
    "PRN",
    "AUX",
    "NUL",
    *(f"COM{number}" for number in range(1, 10)),
    *(f"LPT{number}" for number in range(1, 10)),
}


def _id_error(key: str) -> str | None:
    if not ID_PATTERN.fullmatch(key):
        return "ID에는 영문, 숫자, 밑줄(_), 하이픈(-)만 사용할 수 있습니다."
    if key.upper() in WINDOWS_RESERVED_NAMES:
        return f"ID '{key}'는 Windows에서 파일명으로 사용할 수 없는 예약어입니다."
    return None


def _parse_text_color(value: str) -> tuple[int, int, int, int]:
    if not re.fullmatch(r"#[0-9A-Fa-f]{6}(?:[0-9A-Fa-f]{2})?", value):
        raise ValueError("글자색은 #RRGGBB 또는 #RRGGBBAA 형식으로 입력하세요. 예: #FFFFFF80")
    return ImageColor.getcolor(value, "RGBA")


GENERATOR = "DX12TextAtlasExporter"
APP_VERSION = (Path(__file__).resolve().parents[2] / "VERSION").read_text(encoding="utf-8").strip()
OUTPUT_VERSION = 1


def _digest(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def _json_digest(value: object) -> str:
    return hashlib.sha256(json.dumps(value, sort_keys=True).encode("utf-8")).hexdigest()


def _required_pngs(metadata: dict) -> set[str]:
    """Derive the output list from the render plan, even if a file disappeared."""
    names = {texture["file"] for texture in metadata["textures"]}
    if not names:
        raise ValueError("아틀라스 페이지가 없습니다.")
    for texture in metadata["textures"]:
        names.update(mip["file"] for mip in texture["mips"])
    names.update(f"sprites/{name}" for name in metadata["individual_sprites"]["files"])
    return names


def _stamp_outputs(directory: Path, metadata: dict) -> None:
    metadata["generator"] = {
        "name": GENERATOR,
        "version": APP_VERSION,
        "format_version": OUTPUT_VERSION,
        "files": {name: _digest(directory / name) for name in sorted(_required_pngs(metadata))},
    }
    metadata["generator"]["metadata_sha256"] = _json_digest(metadata)


def _managed_outputs(directory: Path) -> dict[Path, str]:
    """An unmarked, edited or unsupported document never authorizes cleanup."""
    path = directory / "atlas.json"
    if not path.is_file() or path.is_symlink():
        return {}
    try:
        raw = path.read_bytes()
        data = json.loads(raw)
        marker = data["generator"]
        if marker["name"] != GENERATOR or marker["format_version"] != OUTPUT_VERSION:
            return {}
        # The metadata checksum covers the document except the checksum itself.
        expected = marker.pop("metadata_sha256")
        if expected != _json_digest(data):
            return {}
        files = marker["files"]
        if not isinstance(files, dict) or set(files) != _required_pngs(data):
            return {}
        managed = {Path("atlas.json"): hashlib.sha256(raw).hexdigest()}
        for name, checksum in files.items():
            sprite = re.fullmatch(r"sprites/([A-Za-z0-9_-]+)\.png", name)
            if not (re.fullmatch(r"atlas_[0-9]+(?:_mip[0-9]+)?\.png", name)
                    or (sprite and not _id_error(sprite[1]))):
                return {}
            if not re.fullmatch("[0-9a-f]{64}", checksum):
                return {}
            managed[Path(name)] = checksum
        return managed
    except (OSError, KeyError, ValueError, TypeError, RecursionError):
        return {}


class OutputConflictError(FileExistsError):
    def __init__(self, directory: Path, conflicts: dict[str, str]):
        self.files = sorted(conflicts)
        self.token = _json_digest([str(directory.resolve()), conflicts])
        super().__init__("기존 출력 파일을 보호하기 위해 중단했습니다: " + ", ".join(self.files))


def _commit_staged_outputs(
    staging_dir: Path, output_dir: Path, overwrite_token: str | None = None
) -> Path | None:
    """Install staged outputs, keeping a backup for explicitly approved conflicts."""
    staged_files = _managed_outputs(staging_dir)
    if not staged_files:
        raise OSError("스테이징 atlas.json이 없거나 출력 파일 목록이 올바르지 않습니다.")
    new_paths = set(staged_files)
    managed = _managed_outputs(output_dir)
    candidates = new_paths | managed.keys()
    existing: dict[Path, str] = {}
    conflicts = {}
    if any(path.parent == Path("sprites") for path in candidates):
        for sprites in (staging_dir / "sprites", output_dir / "sprites"):
            if sprites.is_symlink() or (sprites.exists() and
                    getattr(sprites.lstat(), "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT):
                raise OSError("연결된 sprites 폴더에는 출력할 수 없습니다.")
    for relative, expected in staged_files.items():
        staged = staging_dir / relative
        if staged.is_symlink() or not staged.is_file() or _digest(staged) != expected:
            raise OSError(f"스테이징 파일이 없거나 변경되었습니다: {relative}")
    for relative in candidates:
        target = output_dir / relative
        if target.is_symlink() or (target.exists() and not target.is_file()):
            if relative in new_paths:
                raise OSError(f"일반 파일이 아닌 출력 경로입니다: {relative}")
            continue
        if not target.is_file():
            continue
        checksum = _digest(target)
        if managed.get(relative) != checksum:
            if relative not in new_paths:
                continue
            conflicts[relative.as_posix()] = checksum
        existing[relative] = checksum
    if conflicts:
        conflict = OutputConflictError(output_dir, conflicts)
        if conflict.token != overwrite_token:
            raise conflict

    backup_dir = Path(tempfile.mkdtemp(prefix=".text-exporter-backup-", dir=output_dir))
    backed_up: list[Path] = []
    installed: list[Path] = []
    cleanup_backup = False

    try:
        for relative_path in sorted(existing, key=lambda path: str(path).casefold()):
            target = output_dir / relative_path
            backup = backup_dir / relative_path
            backup.parent.mkdir(parents=True, exist_ok=True)
            os.replace(target, backup)
            backed_up.append(relative_path)
            if backup.is_symlink() or _digest(backup) != existing[relative_path]:
                raise OSError(f"교체 도중 기존 파일이 변경되었습니다: {relative_path}")

        install_order = sorted(
            new_paths,
            key=lambda path: (path == Path("atlas.json"), str(path).casefold()),
        )
        for relative_path in install_order:
            staged = staging_dir / relative_path
            if staged.is_symlink() or not staged.is_file():
                raise OSError(f"스테이징 출력 파일이 없습니다: {relative_path}")
            target = output_dir / relative_path
            target.parent.mkdir(parents=True, exist_ok=True)
            if target.exists() or target.is_symlink():
                raise OSError(f"교체 도중 새 파일이 발견되었습니다: {relative_path}")
            # On Windows rename also refuses a destination created after the check.
            os.rename(staged, target)
            installed.append(relative_path)
            if target.is_symlink() or _digest(target) != staged_files[relative_path]:
                raise OSError(f"교체 도중 생성 파일이 변경되었습니다: {relative_path}")
        cleanup_backup = not conflicts
        return backup_dir.resolve() if conflicts else None
    except Exception as install_error:
        rollback_errors: list[str] = []
        backed_up_set = set(backed_up)
        installed_set = set(installed)
        for relative_path in reversed(installed):
            if relative_path in backed_up_set:
                continue
            target = output_dir / relative_path
            try:
                if target.is_file() or target.is_symlink():
                    target.unlink()
            except OSError as exc:
                rollback_errors.append(f"새 파일 제거 실패 '{relative_path}': {exc}")
        for relative_path in reversed(backed_up):
            backup = backup_dir / relative_path
            target = output_dir / relative_path
            try:
                target.parent.mkdir(parents=True, exist_ok=True)
                if relative_path not in installed_set and (target.exists() or target.is_symlink()):
                    raise OSError("교체 도중 생긴 파일은 덮어쓸 수 없습니다.")
                os.replace(backup, target)
            except OSError as exc:
                rollback_errors.append(f"기존 파일 복원 실패 '{relative_path}': {exc}")
        if rollback_errors:
            details = "\n".join(rollback_errors)
            raise RuntimeError(
                f"출력 교체와 롤백에 실패했습니다.\n{details}\n"
                f"복구용 백업을 보존했습니다: {backup_dir.resolve()}"
            ) from install_error
        cleanup_backup = True
        raise
    finally:
        # Delete originals only after a successful commit or complete rollback.
        if cleanup_backup:
            shutil.rmtree(backup_dir, ignore_errors=True)


@dataclass(frozen=True)
class AtlasOptions:
    font_path: Path
    font_size: int = 32
    atlas_width: int = 1024
    padding: int = 4
    text_color: str = "#FFFFFFFF"
    power_of_two_height: bool = True
    export_individual: bool = False
    max_atlas_height: int = 4096
    alpha_mode: str = "straight"
    color_bleed: int = 2
    generate_mipmaps: bool = False
    render_scale: float = 1.0
    text_alignment: str = "left"
    line_spacing: int = 4
    layout_mode: str = "packed"
    trim_width: bool = False
    sprite_size_mode: str = "tight"
    sprite_width: int = 512
    sprite_height: int = 128
    vertical_alignment: str = "center"

    @property
    def rendered_padding(self) -> int:
        return round(self.padding * self.render_scale)


def _decode_line_breaks(text: str) -> str:
    """Decode the one-line source format's literal `\n` marker."""
    return text.replace("\r\n", "\n").replace("\r", "\n").replace("\\n", "\n")


def _encode_line_breaks(text: str) -> str:
    return text.replace("\r\n", "\n").replace("\r", "\n").replace("\n", "\\n")


def _integer_text_bbox(bbox: tuple[float, float, float, float]) -> tuple[int, int, int, int]:
    """Expand Pillow's possibly fractional text bounds to integer pixel edges."""
    left, top, right, bottom = bbox
    return math.floor(left), math.floor(top), math.ceil(right), math.ceil(bottom)


def _read_rows(source: str | list[dict], diagnostics: list[dict]) -> list[tuple[int, str, str]]:
    """Keep the original 1-based row even for filtered grids and blank lines."""
    rows = []
    seen: dict[str, int] = {}
    if not isinstance(source, (str, list)):
        raise ValueError("문장 목록은 배열 또는 TXT 문자열이어야 합니다.")
    lines = source.splitlines() if isinstance(source, str) else source
    for number, item in enumerate(lines, 1):
        if isinstance(source, str):
            line = item.strip()
            if not line or line.startswith("#"):
                continue
            if "=" not in line:
                diagnostics.append(_issue("'ID=문장' 형식이 아닙니다.", "id", number))
                continue
            key, text = line.split("=", 1)
            key = key.strip()
            text = _decode_line_breaks(text.strip())
        else:
            if not isinstance(item, dict) or not all(isinstance(item.get(k), str) for k in ("id", "text")):
                diagnostics.append(_issue("ID와 문장은 문자열이어야 합니다.", "id", number))
                continue
            key, text = item["id"], _decode_line_breaks(item["text"]).strip()
            if not key.strip() and not text:
                continue
        error = _id_error(key) if key.strip() else "ID가 비어 있습니다."
        if error:
            diagnostics.append(_issue(error, "id", number))
        elif not text:
            diagnostics.append(_issue("문장이 비어 있습니다.", "text", number))
        elif key.casefold() in seen:
            other = seen[key.casefold()]
            diagnostics.append(_issue(f"ID '{key}'가 {other}행과 중복되었습니다.", "id", number))
        else:
            seen[key.casefold()] = number
            rows.append((number, key, text))
    if not rows and not diagnostics:
        diagnostics.append(_issue("내보낼 문장이 없습니다.", "id"))
    return rows


def _issue(message: str, field: str, row: int | None = None, severity: str = "error") -> dict:
    return {"severity": severity, "row": row, "field": field, "message": message}


def _describe(issue: dict) -> str:
    prefix = f"{issue['row']}행: " if issue["row"] is not None else ""
    return prefix + issue["message"]


def parse_entries(source: str | list[dict]) -> list[tuple[str, str]]:
    """Parse legacy TXT or structured editor rows without interpreting IDs as syntax."""
    diagnostics: list[dict] = []
    rows = _read_rows(source, diagnostics)
    if diagnostics:
        raise ValueError(_describe(diagnostics[0]))
    return [(key, text) for _, key, text in rows]


def inspect_atlas(source: str | list[dict], options: AtlasOptions) -> dict:
    """Validate input and predict atlas dimensions without writing output files."""
    diagnostics: list[dict] = []
    rows = _read_rows(source, diagnostics)
    warnings: list[str] = []

    def result(width: int, heights: list[int]) -> dict:
        return {
            "entries": [(key, text) for _, key, text in rows],
            "errors": [_describe(d) for d in diagnostics if d["severity"] == "error"],
            "warnings": warnings,
            "diagnostics": diagnostics,
            "atlas_width": width,
            "atlas_height": heights[0] if heights else 0,
            "page_count": len(heights),
            "page_heights": heights,
        }

    def error(message: str, field: str, row: int | None = None) -> None:
        diagnostics.append(_issue(message, field, row))

    if options.font_size <= 0:
        error("폰트 크기는 1 이상이어야 합니다.", "font_size")
    if options.render_scale < 1.0 or options.render_scale > 4.0:
        error("렌더 배율은 1× 이상 4× 이하여야 합니다.", "render_scale")
    if options.atlas_width <= 0:
        error("아틀라스 폭은 1 이상이어야 합니다.", "atlas_width")
    if options.max_atlas_height <= 0:
        error("페이지 최대 높이는 1 이상이어야 합니다.", "max_atlas_height")
    elif options.max_atlas_height > 16384:
        error("페이지 최대 높이는 D3D12 한계인 16384px 이하여야 합니다.", "max_atlas_height")
    if options.padding < 0:
        error("패딩은 0 이상이어야 합니다.", "padding")
    if options.text_alignment not in {"left", "center", "right"}:
        error("문장 정렬은 left, center, right 중 하나여야 합니다.", "text_alignment")
    if options.line_spacing < 0:
        error("줄 간격은 0 이상이어야 합니다.", "line_spacing")
    if options.layout_mode not in {"packed", "centered_rows"}:
        error("아틀라스 배치는 packed 또는 centered_rows여야 합니다.", "layout_mode")
    if options.sprite_size_mode not in {"tight", "fixed"}:
        error("문장 영역 방식은 tight 또는 fixed여야 합니다.", "sprite_size_mode")
    if options.sprite_size_mode == "fixed" and (
        options.sprite_width <= 0 or options.sprite_height <= 0
    ):
        error("고정 문장 영역의 폭과 높이는 1 이상이어야 합니다.", "sprite_width")
    if options.vertical_alignment not in {"top", "center", "bottom"}:
        error("세로 정렬은 top, center, bottom 중 하나여야 합니다.", "vertical_alignment")
    if options.alpha_mode not in {"straight", "premultiplied"}:
        error("알파 방식은 straight 또는 premultiplied여야 합니다.", "alpha_mode")
    if options.color_bleed < 0:
        error("색상 확장 픽셀은 0 이상이어야 합니다.", "color_bleed")
    elif options.alpha_mode == "straight" and options.color_bleed > options.padding:
        error("색상 확장 픽셀은 패딩보다 클 수 없습니다.", "color_bleed")

    try:
        _parse_text_color(options.text_color)
    except ValueError as exc:
        error(str(exc), "text_color")

    try:
        rendered_font_size = max(1, round(options.font_size * options.render_scale))
        font = ImageFont.truetype(str(options.font_path), rendered_font_size)
    except Exception as exc:
        error(f"폰트를 열 수 없습니다: {exc}", "font_path")
        return result(options.atlas_width, [])

    measure = ImageDraw.Draw(Image.new("L", (1, 1)))
    rendered_padding = options.rendered_padding
    rendered_line_spacing = max(0, round(options.line_spacing * options.render_scale))
    fixed_sprite_width = max(1, round(options.sprite_width * options.render_scale))
    fixed_sprite_height = max(1, round(options.sprite_height * options.render_scale))
    measurement_alignment = (
        options.text_alignment if options.text_alignment in {"left", "center", "right"} else "left"
    )
    measured: list[dict] = []
    for number, key, text in rows:
        left, top, right, bottom = _integer_text_bbox(
            measure.multiline_textbbox(
                (0, 0),
                text,
                font=font,
                spacing=rendered_line_spacing,
                align=measurement_alignment,
            )
        )
        glyph_width = max(1, right - left)
        glyph_height = max(1, bottom - top)
        if options.sprite_size_mode == "fixed":
            sprite_width = fixed_sprite_width
            sprite_height = fixed_sprite_height
            if glyph_width > sprite_width:
                error(
                    f"'{key}' 문장 폭({glyph_width}px)이 고정 영역 폭({sprite_width}px)보다 큽니다.",
                    "sprite_width", number,
                )
            if glyph_height > sprite_height:
                error(
                    f"'{key}' 문장 높이({glyph_height}px)가 고정 영역 높이({sprite_height}px)보다 큽니다.",
                    "sprite_height", number,
                )
        else:
            sprite_width = glyph_width
            sprite_height = glyph_height
        cell_width = sprite_width + rendered_padding * 2
        cell_height = sprite_height + rendered_padding * 2
        if cell_width > options.atlas_width:
            error(
                f"'{key}' 문장의 폭({cell_width}px)이 아틀라스 폭({options.atlas_width}px)보다 큽니다.",
                "atlas_width", number,
            )
        if cell_height > options.max_atlas_height:
            error(
                f"'{key}' 문장의 높이({cell_height}px)가 페이지 최대 높이({options.max_atlas_height}px)보다 큽니다.",
                "max_atlas_height", number,
            )
        if cell_width <= options.atlas_width and cell_height <= options.max_atlas_height:
            measured.append({"cell_width": cell_width, "cell_height": cell_height})

    page_heights: list[int] = []
    atlas_width = options.atlas_width
    if measured and options.atlas_width > 0 and options.max_atlas_height > 0:
        layout_mode = (
            options.layout_mode
            if options.layout_mode in {"packed", "centered_rows"}
            else "packed"
        )
        used_heights = _pack_measured(
            measured, options.atlas_width, options.max_atlas_height, layout_mode
        )
        atlas_width = _resolve_output_width(
            measured, options.atlas_width, layout_mode, options.trim_width
        )
        page_heights = [_storage_height(height, options) for height in used_heights]

    missing_signatures = set()
    for probe in ("\u0378", "\U0010FFFF"):
        try:
            mask = font.getmask(probe, mode="L")
            missing_signatures.add((mask.size, bytes(mask)))
        except Exception:
            pass

    missing_chars: set[str] = set()
    for number, _, text in rows:
        unsupported = set()
        for char in set(text):
            if char.isspace() or unicodedata.category(char) in {"Cc", "Cf", "Mn"}:
                continue
            try:
                mask = font.getmask(char, mode="L")
                if not mask.getbbox() or (mask.size, bytes(mask)) in missing_signatures:
                    unsupported.add(char)
            except Exception:
                unsupported.add(char)
        if unsupported:
            missing_chars.update(unsupported)
            shown = ", ".join(f"'{c}'(U+{ord(c):04X})" for c in sorted(unsupported)[:20])
            diagnostics.append(_issue(f"폰트에서 지원되지 않을 수 있는 문자: {shown}", "font_path", number, "warning"))

    if missing_chars:
        ordered = sorted(missing_chars, key=ord)
        shown = ", ".join(f"'{char}'(U+{ord(char):04X})" for char in ordered[:20])
        remainder = f" 외 {len(ordered) - 20}자" if len(ordered) > 20 else ""
        warnings.append(f"선택한 폰트에서 지원되지 않을 수 있는 문자: {shown}{remainder}")

    return result(atlas_width, page_heights)


def load_entries(path: Path) -> list[tuple[str, str]]:
    text = path.read_text(encoding="utf-8-sig")
    if path.suffix.lower() != ".json":
        return parse_entries(text)

    data = json.loads(text)
    if isinstance(data, dict):
        return [(str(key), _decode_line_breaks(str(value))) for key, value in data.items()]
    if isinstance(data, list):
        result = []
        for index, item in enumerate(data, start=1):
            if not isinstance(item, dict) or "id" not in item or "text" not in item:
                raise ValueError(f"JSON {index}번째 항목에 id와 text가 필요합니다.")
            result.append((str(item["id"]), _decode_line_breaks(str(item["text"]))))
        return result
    raise ValueError("JSON은 {ID: 문장} 객체 또는 [{id, text}] 배열이어야 합니다.")


def entries_to_editor_text(entries: list[tuple[str, str]]) -> str:
    return "\n".join(f"{key}={_encode_line_breaks(text)}" for key, text in entries)


def _next_power_of_two(value: int) -> int:
    return 1 if value <= 1 else 2 ** math.ceil(math.log2(value))


def _storage_height(used_height: int, options: AtlasOptions) -> int:
    if not options.power_of_two_height:
        return used_height
    return min(_next_power_of_two(used_height), options.max_atlas_height)


def _pack_measured(
    measured: list[dict], atlas_width: int, max_height: int, layout_mode: str = "packed"
) -> list[int]:
    """Assign packed or centered-row coordinates and return each page's used height."""
    if layout_mode == "centered_rows":
        page_index = 0
        y = 0
        page_has_items = False
        used_heights: list[int] = []
        for item in measured:
            if page_has_items and y + item["cell_height"] > max_height:
                used_heights.append(max(1, y))
                page_index += 1
                y = 0
                page_has_items = False
            item["page_index"] = page_index
            item["cell_x"] = (atlas_width - item["cell_width"]) // 2
            item["cell_y"] = y
            y += item["cell_height"]
            page_has_items = True
        if page_has_items:
            used_heights.append(max(1, y))
        return used_heights

    page_index = 0
    x = y = row_height = 0
    page_has_items = False
    used_heights: list[int] = []

    for item in measured:
        if x and x + item["cell_width"] > atlas_width:
            x = 0
            y += row_height
            row_height = 0

        if page_has_items and y + item["cell_height"] > max_height:
            used_heights.append(max(1, y + row_height))
            page_index += 1
            x = y = row_height = 0
            page_has_items = False

        item["page_index"] = page_index
        item["cell_x"] = x
        item["cell_y"] = y
        x += item["cell_width"]
        row_height = max(row_height, item["cell_height"])
        page_has_items = True

    if page_has_items:
        used_heights.append(max(1, y + row_height))
    return used_heights


def _resolve_output_width(
    measured: list[dict], configured_width: int, layout_mode: str, trim_width: bool
) -> int:
    if not trim_width or not measured:
        return configured_width
    if layout_mode == "centered_rows":
        output_width = math.ceil(max(item["cell_width"] for item in measured))
        for item in measured:
            item["cell_x"] = math.floor((output_width - item["cell_width"]) / 2)
        return output_width
    return math.ceil(max(item["cell_x"] + item["cell_width"] for item in measured))


def _apply_color_bleed(
    image: Image.Image, color: tuple[int, int, int, int], pixels: int
) -> Image.Image:
    """Extend RGB under transparent pixels without changing alpha coverage."""
    if pixels <= 0:
        return image
    red, green, blue, alpha = image.split()
    expanded = alpha.filter(ImageFilter.MaxFilter(pixels * 2 + 1))
    mask = expanded.point(lambda value: 255 if value else 0)
    size = image.size
    red = Image.composite(Image.new("L", size, color[0]), red, mask)
    green = Image.composite(Image.new("L", size, color[1]), green, mask)
    blue = Image.composite(Image.new("L", size, color[2]), blue, mask)
    return Image.merge("RGBA", (red, green, blue, alpha))


def _premultiply_alpha(image: Image.Image) -> Image.Image:
    red, green, blue, alpha = image.split()
    return Image.merge(
        "RGBA",
        (
            ImageChops.multiply(red, alpha),
            ImageChops.multiply(green, alpha),
            ImageChops.multiply(blue, alpha),
            alpha,
        ),
    )


def _mip_chain(image: Image.Image, premultiplied: bool = False) -> list[Image.Image]:
    levels = [image]
    while levels[-1].width > 1 or levels[-1].height > 1:
        previous = levels[-1]
        next_size = (max(1, previous.width // 2), max(1, previous.height // 2))
        if premultiplied:
            # Independent Lanczos filtering can leave RGB just above alpha.
            alpha = previous.getchannel("A").resize(next_size, Image.Resampling.LANCZOS)
            rgb = (
                ImageChops.darker(
                    previous.getchannel(channel).resize(next_size, Image.Resampling.LANCZOS), alpha
                )
                for channel in "RGB"
            )
            resized = Image.merge("RGBA", (*rgb, alpha))
        else:
            resized = previous.resize(next_size, Image.Resampling.LANCZOS)
        levels.append(resized)
    return levels


def _generate_atlas_staged(
    entries: list[tuple[str, str]], output_dir: Path, options: AtlasOptions
) -> tuple[list[Path], Path]:
    if (
        options.font_size <= 0
        or options.atlas_width <= 0
        or options.max_atlas_height <= 0
        or options.max_atlas_height > 16384
        or options.padding < 0
        or options.line_spacing < 0
        or options.color_bleed < 0
        or (options.alpha_mode == "straight" and options.color_bleed > options.padding)
        or options.alpha_mode not in {"straight", "premultiplied"}
        or options.text_alignment not in {"left", "center", "right"}
        or options.layout_mode not in {"packed", "centered_rows"}
        or options.sprite_size_mode not in {"tight", "fixed"}
        or (
            options.sprite_size_mode == "fixed"
            and (options.sprite_width <= 0 or options.sprite_height <= 0)
        )
        or options.vertical_alignment not in {"top", "center", "bottom"}
        or options.render_scale < 1.0
        or options.render_scale > 4.0
    ):
        raise ValueError(
            "폰트 크기, 아틀라스 폭과 최대 높이는 유효한 양수이고, 패딩은 0 이상이어야 합니다."
        )
    if not entries:
        raise ValueError("내보낼 문장이 없습니다.")

    color = _parse_text_color(options.text_color)
    seen_ids: set[str] = set()
    for key, text in entries:
        if not key:
            raise ValueError("ID가 비어 있습니다.")
        id_error = _id_error(key)
        if id_error:
            raise ValueError(id_error)
        normalized_key = key.casefold()
        if normalized_key in seen_ids:
            raise ValueError(f"ID '{key}'가 중복되었습니다. Windows 파일명은 대소문자를 구분하지 않습니다.")
        if not text:
            raise ValueError(f"ID '{key}'의 문장이 비어 있습니다.")
        seen_ids.add(normalized_key)

    output_dir.mkdir(parents=True, exist_ok=True)
    json_path = output_dir / "atlas.json"
    rendered_font_size = max(1, round(options.font_size * options.render_scale))
    rendered_padding = options.rendered_padding
    rendered_bleed = round(options.color_bleed * options.render_scale)
    rendered_line_spacing = round(options.line_spacing * options.render_scale)
    fixed_sprite_width = max(1, round(options.sprite_width * options.render_scale))
    fixed_sprite_height = max(1, round(options.sprite_height * options.render_scale))
    font = ImageFont.truetype(str(options.font_path), rendered_font_size)
    measure = ImageDraw.Draw(Image.new("L", (1, 1)))

    measured: list[dict] = []
    for key, text in entries:
        left, top, right, bottom = _integer_text_bbox(
            measure.multiline_textbbox(
                (0, 0),
                text,
                font=font,
                spacing=rendered_line_spacing,
                align=options.text_alignment,
            )
        )
        glyph_width = max(1, right - left)
        glyph_height = max(1, bottom - top)
        if options.sprite_size_mode == "fixed":
            sprite_width = fixed_sprite_width
            sprite_height = fixed_sprite_height
            if glyph_width > sprite_width:
                raise ValueError(
                    f"'{key}' 문장 폭({glyph_width}px)이 고정 영역 폭({sprite_width}px)보다 큽니다."
                )
            if glyph_height > sprite_height:
                raise ValueError(
                    f"'{key}' 문장 높이({glyph_height}px)이 고정 영역 높이({sprite_height}px)보다 큽니다."
                )
        else:
            sprite_width = glyph_width
            sprite_height = glyph_height
        cell_width = sprite_width + rendered_padding * 2
        cell_height = sprite_height + rendered_padding * 2
        if cell_width > options.atlas_width:
            raise ValueError(
                f"'{key}' 문장의 폭({cell_width}px)이 아틀라스 폭({options.atlas_width}px)보다 큽니다."
            )
        if cell_height > options.max_atlas_height:
            raise ValueError(
                f"'{key}' 문장의 높이({cell_height}px)가 페이지 최대 높이({options.max_atlas_height}px)보다 큽니다."
            )
        measured.append(
            {
                "id": key,
                "text": text,
                "bbox": (left, top, right, bottom),
                "glyph_width": glyph_width,
                "glyph_height": glyph_height,
                "sprite_width": sprite_width,
                "sprite_height": sprite_height,
                "cell_width": cell_width,
                "cell_height": cell_height,
            }
        )

    used_heights = _pack_measured(
        measured, options.atlas_width, options.max_atlas_height, options.layout_mode
    )
    atlas_width = _resolve_output_width(
        measured, options.atlas_width, options.layout_mode, options.trim_width
    )
    page_heights = [_storage_height(height, options) for height in used_heights]
    images = [
        Image.new("RGBA", (atlas_width, height), (0, 0, 0, 0))
        for height in page_heights
    ]
    draws = [ImageDraw.Draw(image) for image in images]
    sprites: dict[str, dict] = {}

    individual_dir = output_dir / "sprites"
    if options.export_individual:
        individual_dir.mkdir(exist_ok=True)

    for item in measured:
        page_index = item["page_index"]
        image = images[page_index]
        draw = draws[page_index]
        atlas_height = page_heights[page_index]
        left, top, _, _ = item["bbox"]
        sprite_x = item["cell_x"] + rendered_padding
        sprite_y = item["cell_y"] + rendered_padding
        horizontal_space = item["sprite_width"] - item["glyph_width"]
        vertical_space = item["sprite_height"] - item["glyph_height"]
        if options.text_alignment == "center":
            glyph_x = sprite_x + horizontal_space // 2
        elif options.text_alignment == "right":
            glyph_x = sprite_x + horizontal_space
        else:
            glyph_x = sprite_x
        if options.vertical_alignment == "center":
            glyph_y = sprite_y + vertical_space // 2
        elif options.vertical_alignment == "bottom":
            glyph_y = sprite_y + vertical_space
        else:
            glyph_y = sprite_y
        draw.multiline_text(
            (glyph_x - left, glyph_y - top),
            item["text"],
            font=font,
            fill=color,
            spacing=rendered_line_spacing,
            align=options.text_alignment,
        )

        x0, y0 = sprite_x, sprite_y
        width, height = item["sprite_width"], item["sprite_height"]
        x1, y1 = x0 + width, y0 + height
        sprites[item["id"]] = {
            "text": item["text"],
            "line_count": item["text"].count("\n") + 1,
            "texture_index": page_index,
            "x": x0,
            "y": y0,
            "width": width,
            "height": height,
            "logical_width": (
                options.sprite_width
                if options.sprite_size_mode == "fixed"
                else width / options.render_scale
            ),
            "logical_height": (
                options.sprite_height
                if options.sprite_size_mode == "fixed"
                else height / options.render_scale
            ),
            "content_x": glyph_x,
            "content_y": glyph_y,
            "content_width": item["glyph_width"],
            "content_height": item["glyph_height"],
            "uv": [
                x0 / atlas_width,
                y0 / atlas_height,
                x1 / atlas_width,
                y1 / atlas_height,
            ],
        }

    if options.alpha_mode == "straight":
        images = [_apply_color_bleed(image, color, rendered_bleed) for image in images]
    else:
        images = [_premultiply_alpha(image) for image in images]

    if options.export_individual:
        for item in measured:
            image = images[item["page_index"]]
            if options.sprite_size_mode == "fixed":
                crop_left = item["cell_x"] + rendered_padding
                crop_top = item["cell_y"] + rendered_padding
                crop_right = crop_left + item["sprite_width"]
                crop_bottom = crop_top + item["sprite_height"]
            else:
                crop_left = item["cell_x"]
                crop_top = item["cell_y"]
                crop_right = crop_left + item["cell_width"]
                crop_bottom = crop_top + item["cell_height"]
            image.crop(
                (crop_left, crop_top, crop_right, crop_bottom)
            ).save(individual_dir / f"{item['id']}.png")

    atlas_paths = [output_dir / f"atlas_{index}.png" for index in range(len(images))]
    textures: list[dict] = []
    for index, (image, atlas_path) in enumerate(zip(images, atlas_paths)):
        levels = (
            _mip_chain(image, options.alpha_mode == "premultiplied")
            if options.generate_mipmaps
            else [image]
        )
        mip_metadata = []
        for level, mip_image in enumerate(levels):
            mip_path = atlas_path if level == 0 else output_dir / f"atlas_{index}_mip{level}.png"
            mip_image.save(mip_path)
            mip_metadata.append(
                {
                    "level": level,
                    "file": mip_path.name,
                    "width": mip_image.width,
                    "height": mip_image.height,
                }
            )
        textures.append({
            "index": index,
            "file": atlas_path.name,
            "width": atlas_width,
            "height": page_heights[index],
            "format": "RGBA8",
            "uv_origin": "top-left",
            "mip_levels": len(mip_metadata),
            "mips": mip_metadata,
        })

    if options.alpha_mode == "straight":
        blend_state = {"src_color": "SRC_ALPHA", "dst_color": "INV_SRC_ALPHA"}
    else:
        blend_state = {"src_color": "ONE", "dst_color": "INV_SRC_ALPHA"}
    blend_state.update(
        {
            "color_op": "ADD",
            "src_alpha": "ONE",
            "dst_alpha": "INV_SRC_ALPHA",
            "alpha_op": "ADD",
        }
    )

    metadata = {
        "texture": textures[0],
        "textures": textures,
        "rendering": {
            "alpha_mode": options.alpha_mode,
            "color_bleed": rendered_bleed if options.alpha_mode == "straight" else 0,
            "render_scale": options.render_scale,
            "text_alignment": options.text_alignment,
            "line_spacing": options.line_spacing,
            "rendered_line_spacing": rendered_line_spacing,
            "layout_mode": options.layout_mode,
            "trim_width": options.trim_width,
            "sprite_size_mode": options.sprite_size_mode,
            "sprite_width": options.sprite_width,
            "sprite_height": options.sprite_height,
            "vertical_alignment": options.vertical_alignment,
            "configured_atlas_width": options.atlas_width,
            "mipmaps": options.generate_mipmaps,
            "sampling": {
                "mag_filter": "LINEAR",
                "min_filter": "LINEAR_MIPMAP_LINEAR" if options.generate_mipmaps else "LINEAR",
            },
            "blend_state": blend_state,
        },
        "font": {
            "file": options.font_path.name,
            "size": options.font_size,
            "rendered_size": rendered_font_size,
            "render_scale": options.render_scale,
            "color": options.text_color,
        },
        "individual_sprites": {
            "enabled": options.export_individual,
            "directory": "sprites",
            "files": (
                [f"{item['id']}.png" for item in measured]
                if options.export_individual
                else []
            ),
        },
        "sprites": sprites,
    }

    _stamp_outputs(output_dir, metadata)
    json_path.write_text(json.dumps(metadata, ensure_ascii=False, indent=2), encoding="utf-8")
    return atlas_paths, json_path


def generate_atlas(
    entries: list[tuple[str, str]], output_dir: Path, options: AtlasOptions,
    *, overwrite_token: str | None = None,
) -> tuple[list[Path], Path]:
    paths, metadata, _ = generate_atlas_with_backup(
        entries, output_dir, options, overwrite_token=overwrite_token
    )
    return paths, metadata


def generate_atlas_with_backup(
    entries: list[tuple[str, str]], output_dir: Path, options: AtlasOptions,
    *, overwrite_token: str | None = None,
) -> tuple[list[Path], Path, Path | None]:
    """Generate all files in staging, then install them as one rollback-safe transaction."""
    output_dir.mkdir(parents=True, exist_ok=True)
    json_path = output_dir / "atlas.json"

    with tempfile.TemporaryDirectory(prefix=".text-exporter-stage-", dir=output_dir) as temporary:
        staging_dir = Path(temporary)
        staged_atlases, _ = _generate_atlas_staged(entries, staging_dir, options)
        backup = _commit_staged_outputs(staging_dir, output_dir, overwrite_token)
        atlas_paths = [output_dir / path.name for path in staged_atlases]

    return atlas_paths, json_path, backup
