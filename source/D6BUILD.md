# d6build - building Delphi 6 projects on a build server

`d6build.exe` builds a Delphi 6 project or project group from the command line exactly as D6
Studio's IDE builds it, runs its DUnit tests, measures their code coverage and writes the results in
the formats build servers read. D6 Studio's Setup installs it into Delphi 6's `Bin`, beside
`dcc32.exe`, together with this file.

What D6 Studio is and how Setup installs it: [README.md](README.md), beside this file.

## Why not dcc32 alone

A project D6 Studio builds gets more at its compile than `dcc32` does on its own: sources in UTF-8 or
UTF-16 given to the compiler in its code page (or to the UTF-8 compiler for a program that runs in
UTF-8), the manifest of *Project ▸ Options ▸ Application* (visual styles, DPI awareness, the UTF-8 code
page, the execution level), the build configurations, the resource scripts compiled by `brcc32`, the
modern program header, and the exception reports with their table of routines and lines. `d6build`
runs the same compile as the IDE, so the program a build server makes is the one you build at your
desk.

## Requirements

- Windows with Delphi 6 installed and patched by D6 Studio's Setup (the modernized RTL/VCL), which
  also puts `d6build.exe` into Delphi 6's `Bin`.
- For tests: DUnit on Delphi 6's library path or on the test project's search path (D6 Studio does not
  ship it).
- On GitHub Actions a self-hosted runner, as GitHub's own runners have no Delphi 6.

`d6build` reads the settings of the D6 Studio beside it (`D6Studio.ini`) and Delphi 6's library path
and environment variables, which D6 Studio shares with Delphi 6. It writes none of them.

## Usage

```
d6build <project.dpr | package.dpk | group.bpg> [options]
```

A project group builds its projects in its order. Run `d6build -help` for the list below and the
version.

| Option | What it does |
|---|---|
| `-make` | Compiles only what changed. Without it every unit is compiled again (a clean build). |
| `-config <name>` | Builds the build configuration `<name>` of each project. A project without one of that name fails. |
| `-all-configs` | Builds every build configuration of each project, one after another. |
| `-platform <p>` | Builds for `Win32`, `Win64` (RAD Studio's dcc64 - not a Community Edition's or a trial's, which does not compile from the command line) or `Android` (D6 Studio's own compiler: the project's `.apk`, signed by its keystore - its password from the environment variable `D6BUILD_KEYSTORE_PASSWORD` - or by D6 Studio's debug key), whatever the projects' target platform; without it each project's own. The `.dof` is written back as it was. |
| `-tests` | Runs the DUnit tests of the group's test projects after their build. |
| `-coverage` | Runs the tests and measures which lines of the projects' other units ran. |
| `-junit <file>` | Writes the test results as JUnit XML (runs the tests). |
| `-cobertura <file>` | Writes the coverage as Cobertura XML (runs the tests with coverage). |
| `-inspect` | Runs the code inspections over each project after its build and reports the findings its baseline does not have ([below](#inspections)). |
| `-duplicates` | Searches each project for copied code after its build and reports the copies its baseline does not have ([below](#copied-code)). |
| `-format text` | Messages as D6 Studio shows them: `[Error] Unit1.pas(24): ...` (the default). || `-format msbuild` | Messages as MSBuild writes them: `C:\...\Unit1.pas(24): error D7: ...` - Azure DevOps, Jenkins and TeamCity read them as errors and warnings of the build. |
| `-format github` | Messages as GitHub Actions' workflow commands: `::error file=src/Unit1.pas,line=24::...` - the errors and warnings are marked on the lines of the files, in the run and in a pull request. |
| `-timeout <s>` | Stops a test run that has not ended after `<s>` seconds (600 by default; 0: no limit). |
| `-quiet` | Writes errors only, and the summary of each project. |

Without `-config` and `-all-configs` each project is built in its active configuration. GitHub's paths
are relative to `GITHUB_WORKSPACE`, else to the current folder: run `d6build` in the repository's
folder.

## Exit code

| Code | Meaning |
|---|---|
| 0 | Every project was built and every test passed. |
| 1 | A build failed - also a build event's command (or a project, its configuration or its baseline could not be read). |
| 2 | Every build succeeded, but a test failed, raised an exception or could not run. |
| 3 | The command line is wrong, a file is missing, or no Delphi 6 was found. |
| 4 | Every build succeeded and every test passed, but `-inspect` or `-duplicates` found something new. |
## Tests

With `-tests` (or `-coverage`, `-junit`, `-cobertura`), each test project of the group - a Win32
program whose sources use DUnit's `TestFramework` - is run after its build as D6 Studio's Test
Explorer runs it (*Run ▸ Run Tests*):

- its tests are found in its sources: the classes that descend from `TTestCase` and their published
  methods;
- a *test host* is built from the test project - its own units, with a main block of D6 Studio's that
  runs DUnit's registered tests and reports each result -, written into D6 Studio's data folder; your
  test program is not changed, and its own main block (DUnit's window) does not run;
- the host runs without a window, in the folder of *Run ▸ Parameters* (else the project's output folder),
  with its parameters and environment;
- a failed check is reported at the line of the test where it failed, an exception at the line that
  raised it, with its class and message.

A Win64 test project's host is a 64-bit program built by dcc64 against RAD Studio's DUnit, which its search path or
the Win64 library path names (`$(BDS)\source\DUnit\src`); its tests run as a Win32 project's do. With `-coverage`
it runs under `D6RemoteDebugger64.exe`, the 64-bit debugger, which d6build starts beside itself or in Delphi 6's
`Bin` and ends after the run. A host that cannot be built (`TestFramework` not found: DUnit is not on the paths), that does not start,
runs no test or does not end within `-timeout` counts as a failed test run.

With `-coverage` the host runs under D6 Studio's coverage: each line of the test project's units -
its test units left out - is counted the first time it runs, at almost full speed.

## Inspections

With `-inspect` the code inspections and the search for unused code run over the units of each project that was built,
as *Project ▸ Inspect Project* does in the IDE - the units its source lists, and those only a uses clause names that are in
its folder or on its own search path -, and are compared with the project's baseline, `<project>.d6baseline` beside it:
- a finding the baseline does not have is written as a warning (unused code as a hint) at its line, in the format
  `-format` gives - also with `-quiet` -, and `d6build` ends with exit code 4 unless a build or a test failed;
- the inspections that run are the baseline's, so the build server finds what the IDE finds; without a baseline they
  are those of `D6Studio.ini` beside `d6build.exe`, and every finding is new;
- a file with errors in code insight's eyes is not inspected: a warning says so and fails nothing;
- `d6build` never writes the baseline: accept findings in the IDE and commit the file. One that cannot be read - a
  merge left unfinished - fails the build.

With `-all-configs` the active configuration is inspected.

## Copied code

With `-duplicates` the units of each project that was built are searched for statements that are there more than once, as
*Project ▸ Find Duplicate Code* does in the IDE, and the copies are compared with the same baseline file:

- a new group of copies is written as a warning at each of its places, which names another one, and `d6build` ends with
  exit code 4 unless a build or a test failed;
- a copy is new when its code came to one more routine, or when two copies that were accepted as the same differ now -
  one of them was changed without the other;
- the least size of a copy is the baseline's, else 75 tokens - about ten lines -; without a baseline every copy is new.

`-inspect` and `-duplicates` can be given together.

## Reports

`-junit` writes one test suite per test project and one test case per test: its class
(`Unit.TClass`), name, time, file and line; a failure or an error with its message, class and place;
tests that did not run as skipped. A test host that failed is one more test case in error, so that a
broken run never shows green.

`-cobertura` writes one package per test project and one class per covered unit, with the hits of its
lines and the line rate of each routine. The paths are relative to the folder of the project or group
given.

Both are UTF-8 and read by Jenkins (JUnit, Coverage), Azure DevOps (Publish Test Results, Publish Code
Coverage Results), GitLab (`artifacts:reports`) and GitHub's test-report and coverage actions.

## What d6build changes

- The programs, packages and units, where the project's options put them.
- The project's `.dof`, `.cfg` and `.res` only while it builds: switching to another build
  configuration, recording which configuration the units were built in, and the manifest. They are
  written back as they were when the project is done, so the work tree stays clean. A `.res` or `.cfg`
  the project did not have is made, as the IDE makes it.
- The version's build number is never raised (*Auto-increment build number* is for the IDE only).
- Whatever the project's build events do: d6build runs its pre-build and post-build commands (*Project |
  Options | Build Events*) as the IDE does, in the project's folder, their output in the log and their
  errors as messages. A command that fails fails the build.
- The test hosts, in D6 Studio's data folder; Run's debug information, beside D6 Studio's settings.

## Examples

A release build of a project group, with GitHub's annotations:

```
d6build App.bpg -config Release -format github
```

Every configuration, the tests with their coverage, and both reports:

```
d6build App.bpg -all-configs -coverage -junit out\test-results.xml -cobertura out\coverage.xml
```

A build that also stops at new findings of the code inspections, each marked on its line in a pull request:

```
d6build App.bpg -config Release -inspect -format github
```

### GitHub Actions (self-hosted runner)

```yaml
jobs:
  build:
    runs-on: [self-hosted, windows, delphi6]
    steps:
      - uses: actions/checkout@v4
      - name: Build and test
        run: d6build App.bpg -config Release -coverage -junit out\test-results.xml -cobertura out\coverage.xml -format github
      - name: Keep the reports
        if: always()
        uses: actions/upload-artifact@v4
        with:
          name: test-results
          path: out\
```

Delphi 6's `Bin` must be on the runner's `PATH`, or call `d6build` by its full path
(`C:\Program Files (x86)\Borland\Delphi6\Bin\d6build.exe`).

### Azure Pipelines

```yaml
steps:
  - script: d6build App.bpg -config Release -coverage -junit $(Build.ArtifactStagingDirectory)\tests.xml -cobertura $(Build.ArtifactStagingDirectory)\coverage.xml -format msbuild
  - task: PublishTestResults@2
    condition: always()
    inputs:
      testResultsFormat: JUnit
      testResultsFiles: $(Build.ArtifactStagingDirectory)\tests.xml
  - task: PublishCodeCoverageResults@2
    inputs:
      summaryFileLocation: $(Build.ArtifactStagingDirectory)\coverage.xml
```

### Jenkins

```groovy
bat 'd6build App.bpg -config Release -coverage -junit out\\tests.xml -cobertura out\\coverage.xml -format msbuild'
junit 'out/tests.xml'
recordCoverage tools: [[parser: 'COBERTURA', pattern: 'out/coverage.xml']]
```

`d6build` exits with 2 when only tests failed: a pipeline that should still publish its reports then
runs those steps always, as above.
