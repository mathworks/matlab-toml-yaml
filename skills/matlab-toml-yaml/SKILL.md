---
name: matlab-toml-yaml
description: >-
  Read, create, modify, and write YAML (.yaml, .yml) and TOML (.toml)
  configuration files in MATLAB with readyaml, readtoml, writeyaml, writetoml,
  YAMLData, and TOMLData. Use for matlab.toml, pyproject.toml, .gitlab-ci.yml,
  .github/workflows/ci.yml, compose.yaml, and environment.yml.
---

# MATLAB Toolbox for TOML and YAML

## Overview and prerequisites

This guide describes toolbox version 0.1.7. Check the enabled add-on version in
MATLAB.

```matlab
addons = matlab.addons.installedAddons;
addons.Version(addons.Name == "MATLAB Toolbox for TOML and YAML" & addons.Enabled)
```

For a source checkout, check its revision. For other versions, consult the
function help shipped with that version.

Use this toolbox for configuration files that benefit from MATLAB dot notation,
ordered keys, and conversion to and from MATLAB containers.
It requires MATLAB R2022b or later, with no additional toolboxes.

Install from [File Exchange](https://www.mathworks.com/matlabcentral/fileexchange/184722-matlab-toolbox-for-toml-and-yaml)
with `mpminstall tomlyaml` in MATLAB R2026b or later and MATLAB Online.
For earlier releases, download the `.mltbx` from
[GitHub Releases](https://github.com/mathworks/matlab-toml-yaml/releases),
or add the cloned source's `toolbox` directory to the MATLAB path. Installing
this skill supplies agent instructions; install the MATLAB toolbox separately.

## Function reference

| Function | Purpose | Result or accepted input |
|---|---|---|
| `readyaml(filename)` | Read a YAML file | `matlab.io.config.YAMLData`, or an array for a top-level block sequence |
| `readtoml(filename)` | Read a TOML file | `matlab.io.config.TOMLData` |
| `writeyaml(data, filename)` | Write YAML | Data object, struct, dictionary, or `containers.Map` |
| `writetoml(data, filename)` | Write TOML | Data object, struct, dictionary, or `containers.Map` |
| `yamldata()` / `yamldata(data)` | Create YAML data | Empty object, or import a struct, dictionary, or `containers.Map` |
| `tomldata()` / `tomldata(data)` | Create TOML data | Empty object, or import a struct, dictionary, or `containers.Map` |

Pass explicit output filenames; the writers otherwise create `untitled.yaml`
or `untitled.toml` in the current directory and overwrite existing output files.

## Common workflows

Read, modify, write, and verify a YAML configuration. Both writers default to
six significant digits for floating-point values. Use `Precision=17` when
preserving doubles matters. MATLAB numeric types and large integers can still
change during a round trip.

```matlab
config = readyaml("server_config.yaml");
config.database.port = 5433;
if iskey(config, "cache")
    config.cache.ttl = 7200;
end
show(config);
outputFile = "server_config_updated.yaml";
writeyaml(config, outputFile, Precision=17);
saved = readyaml(outputFile);
assert(isequaln(saved.database.port, config.database.port));
```

For TOML, use `readtoml` and `writetoml` with the same access syntax.
Use `show(config)` to preview serialization with the default precision.

Create a new configuration, including keys with special characters:

```matlab
project = tomldata();
project.project.name = "my-package";
project.("build-system").requires = ["setuptools"; "wheel"];
writetoml(project, "pyproject.toml", ArrayStyle="flow");
```

Import existing MATLAB containers and use the inspection/conversion functions:

```matlab
config = yamldata(struct("name", "MyApp", "debug", true));
keyNames = keys(config);
config = rmfield(config, "debug");
asStruct = struct(config);
asDictionary = dictionary(config);
```

Both writers also accept those containers directly, without an explicit import.

## Working with data objects

- Call methods with function syntax such as `keys(config)`, `iskey(config, "name")`,
  `rmfield(config, "name")`, and `show(config)`. `isfield` is an alias for `iskey`.
  Dot syntax accesses data keys, including keys named `keys` or `show`.
- Use the original key for assignment, as in `config.("build-system") = value`.
  Lookup aliases follow `matlab.lang.makeValidName`, so `config.build_system`
  can resolve `build-system`. Exact keys take precedence. Assigning
  `config.build_system` can create a separate key.
- Assigning `config.new.section.value = 42` creates intermediate data objects.
- Objects have value semantics: `copy = config` gives an independent copy.
  Capture returned modifications, as in `config = rmfield(config, "debug")`.
- `keys(config)` returns original keys in insertion order.
  `struct(config)` converts keys to valid MATLAB identifiers; conversion may
  rename keys or collide. Keep the data object when original key names matter.
  `dictionary(config)` retains original string keys with cell-wrapped values.
- Accessing an absent key on a scalar object errors. Check with `iskey` first.
  On object arrays, lookup errors if every element lacks the key. When only
  some elements lack it, access returns missing values where the type supports
  them. Integer, logical, and heterogeneous values can make access error.

Filter records with `iskey` before accessing an optional key.

```matlab
users = [yamldata(struct("email", "user@example.com")), yamldata()];
withEmail = users(iskey(users, "email"));
```

## Options and edge cases

| Case | Read behavior | Write behavior or workaround |
|---|---|---|
| YAML sequence at the root | Block sequences of mappings return a row array. Root flow sequences can return an empty `YAMLData` object. | Use block syntax at the root. |
| YAML flow sequence with quoted commas | The reader can split a quoted string at a comma. | Use block sequences for strings containing commas. |
| One-item YAML sequence | `ArrayType="cell"` keeps a supported one-item sequence as a cell array. | Assign a cell, as in `config.branches = {"main"}`. |
| YAML nulls and empty sequences | `null`, `~`, valueless keys, and bare sequence items read as `[]`. Sequences containing nulls stay cells. An empty flow sequence `[]` reads as an empty string array even with `ArrayType="cell"`. | Empty arrays and missing values write as `null`. |
| TOML arrays | One-item arrays can read as scalars, mixed arrays can error, and nested numeric arrays can flatten. `readtoml` has no `ArrayType` option. | For a known one-item array, use `config.deps = {config.deps}` before writing. |
| Dates | `readyaml` defaults to `DatetimeType="string"` and uses heuristic date detection in datetime mode. `readtoml` defaults to `DatetimeType="datetime"`. Both accept either value. | `DatetimeType="string"` preserves the date characters on read. The TOML writer emits a quoted string for that value. |
| Missing values in TOML | TOML has no null type. | MATLAB missing values write as empty strings. |

Homogeneous YAML scalar sequences generally become typed column vectors, and
mixed sequences use cells. Typed row vectors assigned to data objects become
columns.

YAML anchors and aliases, tags, multiple documents, complex keys, block scalars,
and multiline plain scalars are unsupported. Flow mappings and nested flow
sequences can be misread. Inspect input for these constructs before rewriting it.

YAML defaults to `ArrayStyle="block"` and TOML to `"auto"`. Both writers accept
`ArrayStyle="flow"` and `"block"`, `NumIndentationSpaces`, and
`SectionSpacing="loose"` or `"compact"`. See the TOML writer reference for table
and string styles. Rewriting a file discards comments and original formatting.
Check important values and sequence structure after rereading.

## Reporting issues

When asked to file a toolbox bug or feature request, use this repository's
[GitHub Issues](https://github.com/mathworks/matlab-toml-yaml/issues).
Check existing issues first. Include a minimal YAML/TOML example, MATLAB and
toolbox versions, and expected versus actual behavior.
For security vulnerabilities, follow [SECURITY.md](https://github.com/mathworks/matlab-toml-yaml/blob/main/SECURITY.md).

## Further reading

- [Reading YAML and parser limitations](https://github.com/mathworks/matlab-toml-yaml/blob/v0.1.7/toolbox/doc/readyaml.md)
- [Reading TOML](https://github.com/mathworks/matlab-toml-yaml/blob/v0.1.7/toolbox/doc/readtoml.md)
- [YAML writer options](https://github.com/mathworks/matlab-toml-yaml/blob/v0.1.7/toolbox/doc/writeyaml.md)
- [TOML writer options](https://github.com/mathworks/matlab-toml-yaml/blob/v0.1.7/toolbox/doc/writetoml.md)
- [Data object reference](https://github.com/mathworks/matlab-toml-yaml/blob/v0.1.7/toolbox/doc/YAMLData.md)
- [Example scripts](https://github.com/mathworks/matlab-toml-yaml/tree/v0.1.7/toolbox/examples)
