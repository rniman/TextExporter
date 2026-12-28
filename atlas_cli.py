from __future__ import annotations

import argparse
import json
from pathlib import Path

from atlas_generator import (
    AtlasOptions, OutputConflictError, generate_atlas, generate_atlas_with_backup,
    inspect_atlas, parse_entries,
)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--config", type=Path, required=True)
    args = parser.parse_args()

    config = json.loads(args.config.read_text(encoding="utf-8-sig"))
    options_data = config["options"]
    options = AtlasOptions(
        font_path=Path(options_data["font_path"]),
        font_size=int(options_data["font_size"]),
        atlas_width=int(options_data["atlas_width"]),
        max_atlas_height=int(options_data.get("max_atlas_height", 4096)),
        padding=int(options_data["padding"]),
        text_color=str(options_data["text_color"]),
        power_of_two_height=bool(options_data["power_of_two_height"]),
        export_individual=bool(options_data["export_individual"]),
        alpha_mode=str(options_data.get("alpha_mode", "straight")),
        color_bleed=int(options_data.get("color_bleed", 2)),
        generate_mipmaps=bool(options_data.get("generate_mipmaps", False)),
        render_scale=float(options_data.get("render_scale", 1.0)),
        text_alignment=str(options_data.get("text_alignment", "left")),
        line_spacing=int(options_data.get("line_spacing", 4)),
        layout_mode=str(options_data.get("layout_mode", "packed")),
        trim_width=bool(options_data.get("trim_width", False)),
        sprite_size_mode=str(options_data.get("sprite_size_mode", "tight")),
        sprite_width=int(options_data.get("sprite_width", 512)),
        sprite_height=int(options_data.get("sprite_height", 128)),
        vertical_alignment=str(options_data.get("vertical_alignment", "center")),
    )
    source = config["entries"] if "entries" in config else config["source"]
    if config.get("action") in {"preview", "validate"}:
        inspection = inspect_atlas(source, options)
        result = {
            "errors": inspection["errors"],
            "warnings": inspection["warnings"],
            "diagnostics": inspection["diagnostics"],
            "atlas_width": inspection["atlas_width"],
            "atlas_height": inspection["atlas_height"],
            "page_count": inspection["page_count"],
            "page_heights": inspection["page_heights"],
            "entry_count": len(inspection["entries"]),
        }
        if config.get("action") == "preview" and not inspection["errors"]:
            atlas_paths, json_path = generate_atlas(
                inspection["entries"], Path(config["output_dir"]), options
            )
            result.update(
                {
                    "atlas": str(atlas_paths[0]),
                    "atlases": [str(path) for path in atlas_paths],
                    "json": str(json_path),
                    "rendered_padding": options.rendered_padding,
                }
            )
        print(json.dumps(result, ensure_ascii=True))
        return

    try:
        atlas_paths, json_path, backup = generate_atlas_with_backup(
            parse_entries(source), Path(config["output_dir"]), options,
            overwrite_token=config.get("overwrite_token"),
        )
    except OutputConflictError as conflict:
        if not config.get("report_conflicts"):
            raise SystemExit(str(conflict)) from None
        print(json.dumps({"conflicts": conflict.files, "overwrite_token": conflict.token}))
        return
    print(
        json.dumps(
            {
                "atlas": str(atlas_paths[0]),
                "atlases": [str(path) for path in atlas_paths],
                "json": str(json_path),
                "backup": str(backup) if backup else None,
            },
            ensure_ascii=True,
        )
    )


if __name__ == "__main__":
    main()
