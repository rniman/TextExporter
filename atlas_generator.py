"""Public atlas API for existing scripts and the command-line interface."""

from src.atlas.generator import (
    APP_VERSION, GENERATOR, ID_PATTERN, OUTPUT_VERSION, WINDOWS_RESERVED_NAMES,
    AtlasOptions, OutputConflictError, entries_to_editor_text, generate_atlas,
    generate_atlas_with_backup, inspect_atlas, load_entries, parse_entries,
)

__all__ = (
    "APP_VERSION", "GENERATOR", "ID_PATTERN", "OUTPUT_VERSION", "WINDOWS_RESERVED_NAMES",
    "AtlasOptions", "OutputConflictError", "entries_to_editor_text", "generate_atlas",
    "generate_atlas_with_backup", "inspect_atlas", "load_entries", "parse_entries",
)
