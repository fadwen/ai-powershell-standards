# Attribution profiles

The installer writes `.github/powershell-attribution.md` into a project when the project does not
have one, and never changes it afterwards. The content comes from this folder:

- `profiles/<owner>.md` when the GitHub owner of the project has a profile. The installer reads the
  owner from the `origin` remote of the project, or from the `-Owner` parameter of the installer.
  The match ignores letter case, as GitHub does.
- `template.md` otherwise. This is the same file with each value empty, and the project completes
  it.

To add a profile, copy `template.md` to `profiles/<owner>.md`, and write the values.

Agents apply the file as DOC-18 in `standards/rules/powershell-help.md` describes.
