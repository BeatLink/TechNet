# TechNet platforms, imported by every host; each sets nothing until its technet.platforms.<category>.<name>.enable is on
# Every .nix file below this folder is imported, so a nested default.nix or a non-module .nix file breaks evaluation

{ lib, ... }:
{
    imports = lib.filter (path: lib.hasSuffix ".nix" (toString path) && path != ./default.nix) (
        lib.filesystem.listFilesRecursive ./.
    );
}
