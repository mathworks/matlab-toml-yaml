---
name: matlab-toml-yaml
description: >-
  Read, create, modify, and write YAML or TOML configuration files in MATLAB
  using the matlab-toml-yaml toolbox and its YAMLData and TOMLData objects.
---

# MATLAB Toolbox for TOML and YAML

## Overview and prerequisites

This guide describes toolbox version 0.1.7.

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

Read, modify, inspect, and write a YAML configuration:

```matlab
config = readyaml("server_config.yaml");
config.database.port = 5433;
if iskey(config, "cache")
    config.cache.ttl = 7200;
end
show(config);
writeyaml(config, "server_config_updated.yaml");
```

For TOML, use `readtoml` and `writetoml` with the same access syntax.
Use `show(config)` to preview the object's serialized representation.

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

- Call methods with function syntax: `keys(config)`, `iskey(config, "name")`,
  `isfield(config, "name")`, `rmfield(config, "name")`, and `show(config)`.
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
  Filter with `items(iskey(items, "name"))` before accessing optional keys.

## Options and edge cases

- **YAML sequences.** Use block syntax for top-level sequences and for sequences
  with strings containing commas. Top-level block sequences of mappings return
  row arrays. Homogeneous scalar sequences generally become typed column vectors,
  and mixed sequences use cells. Typed row vectors assigned to data objects
  become columns.
- **Single-item YAML sequences.** Use `readyaml(file, ArrayType="cell")` to keep
  a supported one-item sequence as a cell array. To create one, assign a cell,
  as in `config.branches = {"main"}`. An empty flow sequence `[]` returns an
  empty string array even with `ArrayType="cell"`.
- **TOML arrays.** `readtoml` has no `ArrayType` option. One-item arrays can read
  as scalars. For a known one-item array, wrap the value in a cell before
  writing, as in `config.deps = {config.deps}`. Mixed arrays can error, and
  nested numeric arrays can flatten.
- **Dates.** `readyaml` defaults to `DatetimeType="string"` and `readtoml`
  defaults to `DatetimeType="datetime"`. Both accept either value. YAML date
  detection is heuristic. `DatetimeType="string"` preserves the date characters
  on read. Writing that value back to TOML emits a quoted string.
- **Nulls and empty values:** YAML `null`, `~`, valueless keys, and bare sequence
  items read as `[]`. Sequences containing nulls stay cells to preserve entries.
  The YAML writer writes empty arrays and missing values as `null`. TOML has no
  null type; its writer represents missing values as empty strings.
- **Precision:** Both writers default to `Precision=6` significant digits for
  floating-point values. Increase precision when needed (for example,
  `Precision=17` for doubles), then verify values after rereading. This does not
  guarantee preservation of every MATLAB numeric type or large integer.
- **Formatting:** YAML defaults to `ArrayStyle="block"`; TOML uses `"auto"`.
  Both support `ArrayStyle="flow"` and `"block"`, `NumIndentationSpaces`, and
  `SectionSpacing="loose"` or `"compact"`. TOML also provides table and string
  style options; consult its writer documentation for the full list.
- **YAML subset:** Anchors/aliases, tags, multiple documents, complex keys,
  literal/folded block scalars, and multiline plain scalars are unsupported.
  Flow mappings and nested flow sequences are not robustly supported. Inspect
  input for these constructs rather than assuming successful parsing preserves
  their meaning.
- **Round trips:** Comments and original formatting are not retained. Treat
  read/modify/write as regenerating a configuration; verify important values
  and sequence structure instead of promising lossless text or type fidelity.

## Reporting issues

When asked to file a toolbox bug or feature request, use this repository's
[GitHub Issues](https://github.com/mathworks/matlab-toml-yaml/issues).
Check existing issues first. Include a minimal YAML/TOML example, MATLAB and
toolbox versions, and expected versus actual behavior.
For security vulnerabilities, follow [SECURITY.md](https://github.com/mathworks/matlab-toml-yaml/blob/main/SECURITY.md).

## Further reading

- [Reading YAML and parser limitations](https://github.com/mathworks/matlab-toml-yaml/blob/main/toolbox/doc/readyaml.md)
- [Reading TOML](https://github.com/mathworks/matlab-toml-yaml/blob/main/toolbox/doc/readtoml.md)
- [YAML writer options](https://github.com/mathworks/matlab-toml-yaml/blob/main/toolbox/doc/writeyaml.md)
- [TOML writer options](https://github.com/mathworks/matlab-toml-yaml/blob/main/toolbox/doc/writetoml.md)
- [Data object reference](https://github.com/mathworks/matlab-toml-yaml/blob/main/toolbox/doc/YAMLData.md)
- [Example scripts](https://github.com/mathworks/matlab-toml-yaml/tree/main/toolbox/examples)
