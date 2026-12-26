# Readers for the config files in files/ulu-packages, so NixOS uses the same values as the other distros
{ lib }:
let
  inherit (lib)
    concatStringsSep
    elemAt
    filter
    hasPrefix
    head
    length
    listToAttrs
    nameValuePair
    removePrefix
    removeSuffix
    replaceStrings
    splitString
    tail
    trim
    ;

  configLines =
    file:
    filter (l: l != "" && !hasPrefix "#" l && !hasPrefix ";" l) (
      map trim (splitString "\n" (builtins.readFile file))
    );

  splitPair =
    sep: line:
    let
      parts = splitString sep line;
    in
    nameValuePair (trim (head parts)) (trim (concatStringsSep sep (tail parts)));

  words = line: filter (w: w != "") (splitString " " (replaceStrings [ "\t" ] [ " " ] line));

  unquote = q: s: if hasPrefix q s then removeSuffix q (removePrefix q s) else s;

  number = s: if builtins.match "[0-9]+" s != null then lib.toIntBase10 s else s;
in
rec {
  # key = value
  keyValue =
    file:
    listToAttrs (
      map (l: lib.mapAttrs (n: v: if n == "value" then unquote "\"" v else v) (splitPair "=" l)) (
        configLines file
      )
    );

  sysctl = file: lib.mapAttrs (_: number) (keyValue file);

  # Key value (sshd_config)
  spaced = file: listToAttrs (map (splitPair " ") (configLines file));

  ini =
    file:
    let
      step =
        acc: line:
        if hasPrefix "[" line then
          acc // { section = removeSuffix "]" (removePrefix "[" line); }
        else
          let
            pair = splitPair "=" line;
          in
          acc
          // {
            result = acc.result // {
              ${acc.section} = (acc.result.${acc.section} or { }) // {
                ${pair.name} = pair.value;
              };
            };
          };
    in
    (lib.foldl' step {
      section = "";
      result = { };
    } (configLines file)).result;

  # GRUB_CMDLINE_LINUX_DEFAULT + GRUB_CMDLINE_LINUX
  kernelParams =
    file:
    lib.concatMap (l: words (elemAt (splitString "\"" l) 1)) (
      filter (hasPrefix "GRUB_CMDLINE_LINUX") (configLines file)
    );

  # limits.conf
  limits =
    file:
    map (
      l:
      let
        w = words l;
      in
      {
        domain = elemAt w 0;
        type = elemAt w 1;
        item = elemAt w 2;
        value = elemAt w 3;
      }
    ) (configLines file);

  # Text of a script between two markers. Fails the build when a marker is renamed instead of dropping code
  section =
    file: from: to:
    let
      after = splitString from (builtins.readFile file);
      body = splitString to (elemAt after 1);
    in
    if length after < 2 then
      throw "ULU: marker '${trim from}' not found in ${toString file}"
    else if length body < 2 then
      throw "ULU: marker '${trim to}' not found in ${toString file}"
    else
      head body;
}
