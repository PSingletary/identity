# style-rules.md — rulebook for IdEntity (stream STYLE)

Leg: SA-1-Style-And-Help (final). Updated 2026-12-27 (UTC) after LEG 3. Rows are limited to pages
fetched and logged in `research/_cache/fetch-log.jsonl`; canonical rows/dates live in `corpus.json`
and `sources.md`. PoshCode guide content is pinned to commit
`d1c6ae146b1060ec4844afc393161c6237bd85a7` (2023-05-19) and licensed CC BY-SA 4.0. Microsoft Learn `about_*` pages fetched at
`?view=powershell-7.6`. Quote column is verbatim (<=60 words); a generator asserts every quote
against the cached page text. `standard|opinion` follows the source's own framing: PoshCode calls
its material *practices and guidelines, not rules* and marks the Style Guide PREVIEW, so its rules
are 'opinion' unless the guide states a hard requirement; Microsoft page statements are 'standard'.

## Status of PoshCode guide sections (live TOC, 15 section files)

All 15 section files listed on the repo landing-page TOC are fetched and cited, plus one extra
section (Best-Practices/Writing-Parameter-Blocks.md) that only the Best-Practices/Introduction TOC
lists — the two live TOCs disagree, recorded as conflict in corpus.json (V9).
Sections the guide itself marks as stubs/dated: Best-Practices/Naming-Conventions.md (TODO stub),
Best-Practices/Metadata-Versioning-and-Packaging.md (single TODO line),
Best-Practices/Output-and-Formatting.md (ROUGH DRAFT), Style-Guide/Readability.md (TODO merge note).

## A. PoshCode — guide-level meta (landing page)

Source: https://github.com/PoshCode/PowerShellPracticeAndStyle (tier 3).

| # | Rule | Source | Quote | Rationale | Kind |
|---|---|---|---|---|---|
| P1 | Guide points are practices/guidelines, not rules | github.com/PoshCode/PowerShellPracticeAndStyle | the points in the Best Practices documents and the Style Guide are referred to as practices and guidelines, not rules. | Guide disclaims dogmatism | opinion |
| P2 | Style Guide marked PREVIEW / in flux | github.com/PoshCode/PowerShellPracticeAndStyle | The PowerShell Style Guide in particular is in PREVIEW, and we are still actively working out our disagreements about the rules in the guide through the GitHub issues system. | Flag any Style Guide rule as provisional | opinion |
| P3 | Best practices are a starting point | github.com/PoshCode/PowerShellPracticeAndStyle | Best Practices are what you should usually do as a starting point. | Guide's own framing | opinion |

## B. Style Guide — Documentation and Comments

Source (all rows): https://raw.githubusercontent.com/PoshCode/PowerShellPracticeAndStyle/d1c6ae146b1060ec4844afc393161c6237bd85a7/Style-Guide/Documentation-and-Comments.md (tier 3). Guide hedges location rules: 'Of course, that's not to say that putting them elsewhere is wrong -- but this is easier to do, and harder to forget to update.'

| # | Rule | Source | Quote | Rationale | Kind |
|---|---|---|---|---|---|
| D1 | DOC-01: always write comment-based help | Style-Guide/Documentation-and-Comments.md | You should always write comment-based help in your scripts and functions. | Discoverability (help/Get-Help) | opinion |
| D2 | Every function needs a Synopsis | Style-Guide/Documentation-and-Comments.md | Every script function command should have at least a short statement describing its function. | The guide follows: 'That is the Synopsis' | opinion |
| D3 | Document every parameter | Style-Guide/Documentation-and-Comments.md | Each parameter should be documented. | Help completeness | opinion |
| D4 | Preferred parameter doc location is a comment above the parameter in param() (or .PARAMETER) | Style-Guide/Documentation-and-Comments.md | the preferred location for parameter documentation comments is within the param block, directly above each parameter. | Guide: closer to code keeps docs current; MS notes .PARAMETER wins if both exist | opinion |
| D5 | An example for each major use case | Style-Guide/Documentation-and-Comments.md | Your help should always provide an example for each major use case. | Help completeness / discoverability | opinion |
| D6 | Place documentation comment inside the function, at the top | Style-Guide/Documentation-and-Comments.md | documentation comments should be placed INSIDE the function, rather than above. | Guide: easier to keep with function; guide says elsewhere is not wrong | opinion |
| D7 | Write help in simple language; complete but concise | Style-Guide/Documentation-and-Comments.md | Comment-based help should be written in simple language. | Audience is users trying to use the function | opinion |
| D8 | Put detailed explanations in Notes | Style-Guide/Documentation-and-Comments.md | If you want to provide detailed explanations about how your tool works, use the Notes section for that. | Keeps Synopsis/Description short | opinion |
| D9 | Comments in English, complete sentences | Style-Guide/Documentation-and-Comments.md | Comments should be in English, and should be complete sentences. | Readability | opinion |
| D10 | Comments explain reasoning, not what the code does | Style-Guide/Documentation-and-Comments.md | comments should serve to your reasoning and decision-making, not attempt to explain what a command does. | Self-explanatory PowerShell | opinion |
| D11 | Keep comments up to date | Style-Guide/Documentation-and-Comments.md | Comments that contradict the code are worse than no comments. | Correctness of docs | opinion |
| D12 | Long doc blocks use <# #> with comment chars on own lines, indented | Style-Guide/Documentation-and-Comments.md | it is recommended to use the <# ... #> block comment syntax, but you should place the comment characters on their own lines, and indent the comment: | Legibility when frequently edited | opinion |
| D13 | Inline comments separated by at least two spaces | Style-Guide/Documentation-and-Comments.md | They should be separated from the code statement by at least two spaces | Readability | opinion |
| D14 | Block comment lines start with # and a single space | Style-Guide/Documentation-and-Comments.md | Each line should start with a # and a single space. | Consistency | opinion |
| D15 | Help displays for `help Get-Example` or `Get-Example -?` | Style-Guide/Documentation-and-Comments.md | Comment-based help is displayed when the user types help Get-Example or Get-Example -?, etc. | CONFLICT: Get-Help cmdlet page says -? 'only works for cmdlets' — both recorded verbatim; treat -? on functions as unverified | opinion |

## C. Style Guide — Code Layout and Formatting

Source (all rows): https://raw.githubusercontent.com/PoshCode/PowerShellPracticeAndStyle/d1c6ae146b1060ec4844afc393161c6237bd85a7/Style-Guide/Code-Layout-and-Formatting.md (tier 3). The guide itself says 'Some of them are arbitrary rules' and that project rules always trump these.

| # | Rule | Source | Quote | Rationale | Kind |
|---|---|---|---|---|---|
| C1 | Four spaces per indent level | Style-Guide/Code-Layout-and-Formatting.md | Use four spaces per indentation level | Default in most PowerShell editors | opinion |
| C2 | Max line length 115 | Style-Guide/Code-Layout-and-Formatting.md | Limit lines to 115 characters when possible. | No horizontal scrolling; guide calls it 'particularly flexible' | opinion |
| C3 | Two blank lines around function/class definitions | Style-Guide/Code-Layout-and-Formatting.md | Surround function and class definitions with two blank lines. | Easy scanning | opinion |
| C4 | End each file with a single blank line | Style-Guide/Code-Layout-and-Formatting.md | End each file with a single blank line. | Consistency | opinion |
| C5 | No trailing whitespace | Style-Guide/Code-Layout-and-Formatting.md | Lines should not have trailing whitespace. | Avoids no-op diffs | opinion |
| C6 | Always start scripts/functions with [CmdletBinding()] | Style-Guide/Code-Layout-and-Formatting.md | All of your scripts or functions should start life as something like this snippet: | Advanced function features | opinion |
| C7 | One True Brace Style (opening brace end of line, closing brace start of line) | Style-Guide/Code-Layout-and-Formatting.md | Because this choice was somewhat contentious in the community (about 1/3 of voters opposed) | Guide admits it was contentious; consistent with scriptblock parameters | opinion |
| C8 | Write blocks in execution order: param(), begin, process, end | Style-Guide/Code-Layout-and-Formatting.md | Having a script written in the order of execution makes the intent clearer. | Maintainability | opinion |
| C9 | Single space around parameter names and operators | Style-Guide/Code-Layout-and-Formatting.md | You should use a single space around parameter names and operators | Readability | opinion |
| C10 | Avoid semicolons as line terminators | Style-Guide/Code-Layout-and-Formatting.md | PowerShell will not complain about extra semicolons, but they are unnecessary | Cleaner diffs | opinion |
| C11 | PascalCase public identifiers; help keywords UPPERCASE; language keywords lowercase | Style-Guide/Code-Layout-and-Formatting.md | The keywords in comment-based help are written in UPPERCASE to make it easy to spot them among the dense prose of documentation. | Readability convention | opinion |
| C12 | Prefer implied line continuation (parens/brackets/braces) over backtick | Style-Guide/Code-Layout-and-Formatting.md | these should always be used in preference to the backtick for line continuation when applicable | Robustness | opinion |

## D. Style Guide — Function Structure

Source (all rows): https://raw.githubusercontent.com/PoshCode/PowerShellPracticeAndStyle/d1c6ae146b1060ec4844afc393161c6237bd85a7/Style-Guide/Function-Structure.md (tier 3).

| # | Rule | Source | Quote | Rationale | Kind |
|---|---|---|---|---|---|
| F1 | Avoid `return`; put the object on its own | Style-Guide/Function-Structure.md | Avoid using the return keyword in your functions. Just place the object variable on its own. | Pipeline semantics (see about_Return) | opinion |
| F2 | Advanced functions return objects in the process block | Style-Guide/Function-Structure.md | In Advanced Functions you return objects inside the Process {} block | Pipeline streaming | opinion |
| F3 | Always use CmdletBinding | Style-Guide/Function-Structure.md | Always use CmdletBinding attribute. | Common parameters, validation, pipeline | opinion |
| F4 | Have a process block when any parameter takes pipeline input | Style-Guide/Function-Structure.md | Always have at least a process {} code block if any parameters takes values from the pipeline. | Record-by-record processing (MS: process block required) | opinion |
| F5 | OutputType attribute when returning objects | Style-Guide/Function-Structure.md | Specify an OutputType attribute if the advanced function returns an object or collection of objects. | Tooling/discovery | opinion |
| F6 | DefaultParameterSetName whenever any parameter uses ParameterSetName | Style-Guide/Function-Structure.md | When a ParameterSetName is used in any of the parameters, always provide a DefaultParameterSetName in the CmdletBinding attribute. | Predictable binding | opinion |
| F7 | Use parameter validation attributes instead of body validation | Style-Guide/Function-Structure.md | When using advanced functions or scripts with CmdletBinding attribute avoid validating parameters in the body of the script when possible and use parameter validation attributes instead. | Enumerated validation attributes: AllowNull, AllowEmptyString, AllowEmptyCollection, ValidateCount, ValidateLength, ValidatePattern, ValidateRange, ValidateScript, ValidateSet, ValidateNotNull, ValidateNotNullOrEmpty | opinion |

## E. Style Guide — Naming Conventions

Source (all rows): https://raw.githubusercontent.com/PoshCode/PowerShellPracticeAndStyle/d1c6ae146b1060ec4844afc393161c6237bd85a7/Style-Guide/Naming-Conventions.md (tier 3).

| # | Rule | Source | Quote | Rationale | Kind |
|---|---|---|---|---|---|
| N1 | Use full command names, not aliases | Style-Guide/Naming-Conventions.md | use the more universally known full command name. | Portability/readability; guide mentions Invoke-Formatter | opinion |
| N2 | Use full parameter names | Style-Guide/Naming-Conventions.md | prefer the use of full explicit names for commands and parameters rather than aliases or short forms. | Avoid breaking on parameter-set changes | opinion |
| N3 | Use full explicit paths based on $PSScriptRoot | Style-Guide/Naming-Conventions.md | it's best to avoid using relative paths altogether | .NET/native apps use [Environment]::CurrentDirectory | opinion |
| N4 | Avoid ~ for the home folder | Style-Guide/Naming-Conventions.md | This isn't really a style issue, but it's an important rule for code you intend to share anyway. | ~ depends on the current provider; use ${Env:UserProfile} | opinion |

## F. Best Practices — Building Reusable Tools

Source (all rows): https://raw.githubusercontent.com/PoshCode/PowerShellPracticeAndStyle/d1c6ae146b1060ec4844afc393161c6237bd85a7/Best-Practices/Building-Reusable-Tools.md (tier 3). Guide marks the PURE subsection: 'TODO: The "PURE" section is dubious at best. We need to discuss it.'

| # | Rule | Source | Quote | Rationale | Kind |
|---|---|---|---|---|---|
| B1 | TOOL-02: make code modular (functions in script modules) | Best-Practices/Building-Reusable-Tools.md | Generally, people tend to feel that most working code - that is, your code which does things - should be modularized into functions and ideally stored in script modules. | Reuse | opinion |
| B2 | TOOL-03: tools take input from parameters and output to the pipeline | Best-Practices/Building-Reusable-Tools.md | Tools should accept input from parameters and should (in most cases) produce any output to the pipeline | Reusability | opinion |
| B3 | TOOL-04: Verb-Noun with approved verbs | Best-Practices/Building-Reusable-Tools.md | Use the verb-noun convention, and use the PowerShell standard verbs. | Import warnings for unapproved verbs | opinion |
| B4 | TOOL-05: PowerShell-standard parameter naming | Best-Practices/Building-Reusable-Tools.md | Use PowerShell standard parameter naming | Consistency with native cmdlets ($ComputerName, $ServerInstance) | opinion |
| B5 | TOOL-06: tools output raw, unmanipulated data | Best-Practices/Building-Reusable-Tools.md | The community generally agrees that tools should output raw data. | Reusability; format via views | opinion |
| B6 | WAST-01: don't reinvent the wheel | Best-Practices/Building-Reusable-Tools.md | Don't re-invent the wheel | Check built-in commands first | opinion |
| B7 | PURE-01: use native PowerShell where possible | Best-Practices/Building-Reusable-Tools.md | Use native PowerShell where possible | GUIDE FLAGS THIS SUBSECTION DUBIOUS ('dubious at best') | opinion |
| B8 | PURE-03: document why PowerShell was not used | Best-Practices/Building-Reusable-Tools.md | Document the reason for using tools other than PowerShell in your comments. | Justifies .NET/DirectoryServices use if documented | opinion |

## G. Best Practices — Output and Formatting (DATED: guide says ROUGH DRAFT)

Source (all rows): https://raw.githubusercontent.com/PoshCode/PowerShellPracticeAndStyle/d1c6ae146b1060ec4844afc393161c6237bd85a7/Best-Practices/Output-and-Formatting.md (tier 3). File header: 'TODO: This whole document is STILL ROUGH DRAFT' — treat every row as opinion and re-check at MERGE.

| # | Rule | Source | Quote | Rationale | Kind |
|---|---|---|---|---|---|
| O1 | Do not use Write-Host unless Show/Format verb or interactive prompt | Best-Practices/Output-and-Formatting.md | Generally, you should consider the other Write-* commands first when trying to give information to the user. | Write-Host output is not pipeline data (MS: writes to Information stream) | opinion |
| O2 | Write-Progress for progress (ephemeral) | Best-Practices/Output-and-Formatting.md | Use Write-Progress to give progress information to someone running your script | User feedback | opinion |
| O3 | Write-Verbose for detail (useful but not necessary) | Best-Practices/Output-and-Formatting.md | Use Write-Verbose to give details to someone running your script | User feedback | opinion |
| O4 | Write-Debug for maintainer information | Best-Practices/Output-and-Formatting.md | Use Write-Debug to give information to someone maintaining your script | Debugging | opinion |
| O5 | Use CmdletBinding when using output streams | Best-Practices/Output-and-Formatting.md | Using CmdletBinding is particularly important, however, when you're using Write-Verbose and Write-Debug | Enables -Verbose/-Debug switches | opinion |
| O6 | Do not use format commands inside functions; use .format.ps1xml | Best-Practices/Output-and-Formatting.md | You should not use format commands inside functions. | Data vs view separation | opinion |
| O7 | Output only one kind of object; use [OutputType()] | Best-Practices/Output-and-Formatting.md | You should avoid mixing different types of objects in the output of a single command | Formatter stability; tooling | opinion |

## H. Best Practices — Error Handling

Source (all rows): https://raw.githubusercontent.com/PoshCode/PowerShellPracticeAndStyle/d1c6ae146b1060ec4844afc393161c6237bd85a7/Best-Practices/Error-Handling.md (tier 3).

| # | Rule | Source | Quote | Rationale | Kind |
|---|---|---|---|---|---|
| E1 | ERR-01: use -ErrorAction Stop on cmdlets when trapping | Best-Practices/Error-Handling.md | When trapping an error, try to use -ErrorAction Stop on cmdlets to generate terminating, trappable exceptions. | Makes errors catchable | opinion |
| E2 | ERR-02: set $ErrorActionPreference Stop for non-cmdlets, reset to Continue afterwards | Best-Practices/Error-Handling.md | When executing something other than a cmdlet, set $ErrorActionPreference = 'Stop' before executing, and re-set to Continue afterwards. | Catchable errors for .NET/native calls | opinion |
| E3 | ERR-03: avoid flags to handle errors; put the transaction in try | Best-Practices/Error-Handling.md | Avoid using flags to handle errors | Easier logic flow | opinion |
| E4 | ERR-04: avoid $? | Best-Practices/Error-Handling.md | Avoid using $? | $? only reports the last command's own success flag | opinion |
| E5 | ERR-05: avoid null-variable tests as error condition | Best-Practices/Error-Handling.md | Avoid testing for a null variable as an error condition | Logically contorted; guide notes exceptions exist | opinion |
| E6 | ERR-06: copy $_ / $Error[0] to your own variable in catch | Best-Practices/Error-Handling.md | Within a catch block, $_ will contain the last error that occurred, as will $Error[0]. | Later commands can overwrite them | opinion |

## I. Best Practices — Naming Conventions (STUB)

Source: https://raw.githubusercontent.com/PoshCode/PowerShellPracticeAndStyle/d1c6ae146b1060ec4844afc393161c6237bd85a7/Best-Practices/Naming-Conventions.md (tier 3). Only two TODO lines are published: 'Capitalization guidelines' (issue #36) and 'Command Prefixes' (issue #23). No rules admissible from this section; use Style-Guide/Naming-Conventions instead.

## J. Microsoft Learn standards (repeat of LEG 1 rows; see LEG 1 history in git)

The M1-M20 Microsoft rows from LEG 1 remain valid and unchanged (about_Comment_Based_Help,
about_Functions_Advanced_Parameters, about_CommonParameters, about_Functions_CmdletBindingAttribute,
about_Output_Streams, about_Return, about_Functions_Advanced_Methods, about_Try_Catch_Finally,
about_Splatting, about_Automatic_Variables). New LEG 2 Microsoft rules:

| # | Rule | Source | Quote | Rationale | Kind |
|---|---|---|---|---|---|
| M21 | Manifest required to publish to PowerShell Gallery | https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_module_manifests | Manifests aren't required to load a module but they're required to publish a module to the PowerShell Gallery. | Gallery requirement | standard |
| M22 | Validate the manifest with Test-ModuleManifest before publishing | https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_module_manifests | You can use Test-ModuleManifest to validate a module manifest before you publish your module. | Pre-publish validation | standard |
| M23 | HelpInfoURI in manifest points at HelpInfo XML for Updatable Help | https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_module_manifests | This setting specifies the internet address of the HelpInfo XML file for the module. | Updatable Help (PS 3.0+) | standard |
| M24 | Module help topics must use about_<name>.help.txt naming | writing-help-for-windows-powershell-modules | The filename must use the about_<name>.help.txt format, such as about_MyModule.help.txt. | Get-Help recognises them | standard |
| M25 | Module help lives in language-specific subdirectories of the module directory | writing-help-for-windows-powershell-modules | The Get-Help cmdlet looks for module Help topic files in language-specific subdirectories of the module directory. | Placement, e.g. <ModulePath>/<Module>/<en-US>/ | standard |
| M26 | Without help topics Get-Help shows autogenerated help (no descriptions) | writing-help-for-windows-powershell-modules | If the module doesn't contain help topics and there are no help topics for the commands in the module on the user's computer, Get-Help displays auto-generated help. | Why help content is required for discoverability | standard |
| M27 | Content guidelines: UTF-8 with BOM and 80-char lines for conceptual help | writing-help-for-windows-powershell-modules | Use UTF-8 with BOM encoding to ensure any special (multi-byte) characters display correctly. | Console readability | standard |
| M28 | Modules: manifest Required matrix (Yes / No / PowerShell Gallery) | https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_module_manifests | The keys-value pairs in the hash table describe the contents and attributes of the module, define the prerequisites, and control how the components are processed. | Manifest settings reference; see manifest-keys.md leg | standard |
| M29 | --ErrorAction / $ConfirmPreference defaults | https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_preference_variables | Most cmdlets and functions keep the default value of Medium for ConfirmImpact. | ConfirmImpact default Medium; $ConfirmPreference default High | standard |
| M30 | #Requires applies globally and must be met before the script executes | https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_requires | All #Requires statements are always applied globally, and must be met, before the script can execute. | Placement does not limit scope | standard |

## K. Style Guide — Introduction

Source: https://raw.githubusercontent.com/PoshCode/PowerShellPracticeAndStyle/d1c6ae146b1060ec4844afc393161c6237bd85a7/Style-Guide/Introduction.md (tier 3).

| # | Rule | Source | Quote | Rationale | Kind |
|---|---|---|---|---|---|
| I1 | Recommendations are just recommendations | Style-Guide/Introduction.md | although the recommendations of this guide are just recommendations, if you follow them, you will write PowerShell code that is more easily read, understood, and maintained. | Guide frames itself as advice | opinion |
| I2 | Shared style habits make community code readable | Style-Guide/Introduction.md | This document is an attempt to come to an agreement on a style-guide because we know that the more people follow the same set of code-style habits, the more readable the community's code will be. | Stated purpose | opinion |

## L. Style Guide — Readability (DATED: guide marks section for merge/rewrite)

Source: https://raw.githubusercontent.com/PoshCode/PowerShellPracticeAndStyle/d1c6ae146b1060ec4844afc393161c6237bd85a7/Style-Guide/Readability.md (tier 3). File opens with a TODO to merge into Code Layout and Formatting and rewrite the backticks rule (issue #15).

| # | Rule | Source | Quote | Rationale | Kind |
|---|---|---|---|---|---|
| R1 | READ-01: indent code inside constructs | Style-Guide/Readability.md | The convention is to indent within constructs, to make it clearer what "belongs to" the construct. | Readability | opinion |
| R2 | READ-02: avoid backticks as line continuation | Style-Guide/Readability.md | the community feels you should avoid using those backticks as "line continuation characters" when possible. | Hard to read/mistype; use splatting | opinion |
| R3 | Splatting replaces backtick line breaks | Style-Guide/Readability.md | It lets you get the same nice, broken-out formatting without using the backtick. | Alternative to backticks | opinion |
| R4 | Section flagged for rewrite | Style-Guide/Readability.md | TODO: This section should probably be merged to | DATED/FLAKY per the guide itself | opinion |

## M. Best Practices — Introduction (and TOC conflict)

Source: https://raw.githubusercontent.com/PoshCode/PowerShellPracticeAndStyle/d1c6ae146b1060ec4844afc393161c6237bd85a7/Best-Practices/Introduction.md (tier 3).

| # | Rule | Source | Quote | Rationale | Kind |
|---|---|---|---|---|---|
| BI1 | Best practices are not hard-and-fast rules | Best-Practices/Introduction.md | Remember that best practices are not hard-and-fast rules. | Guide's own framing | opinion |
| BI2 | Best practices are starting points to deviate from when appropriate | Best-Practices/Introduction.md | They are the things you should usually do as a starting point, and should deviate from when it's appropriate. | Guide's own framing | opinion |
| BI3 | Guide acknowledges a sysadmin perspective bias | Best-Practices/Introduction.md | the perspective of these guidelines has so-far been strongly influenced by system administrator practitioners, less-so by language geeks and developers. | Take with a grain of salt | opinion |
| BI4 | TOC lists 'Writing Parameter Blocks' (absent from landing TOC) | Best-Practices/Introduction.md | Writing Parameter Blocks | CONFLICT (V9): section exists (HTTP 200) and was fetched; landing TOC omits it | opinion |

## N. Best Practices — Performance

Source: https://raw.githubusercontent.com/PoshCode/PowerShellPracticeAndStyle/d1c6ae146b1060ec4844afc393161c6237bd85a7/Best-Practices/Performance.md (tier 3).

| # | Rule | Source | Quote | Rationale | Kind |
|---|---|---|---|---|---|
| PF1 | PERF-01: if performance matters, measure it | Best-Practices/Performance.md | test the performance using Measure-Command or the Profiler module, or some other tool. | Measure on the target version/hardware | opinion |
| PF2 | PERF-02: weigh performance against readability | Best-Practices/Performance.md | It's okay to use a slower-performing technique that is easier to read, understand, and maintain | Small gains may not be worth it | opinion |
| PF3 | PERF-03: ranking guideline language > framework > script > pipeline | Best-Practices/Performance.md | Language features are faster than features of the .NET Framework | Guideline only — always measure | opinion |

## O. Best Practices — Security

Source: https://raw.githubusercontent.com/PoshCode/PowerShellPracticeAndStyle/d1c6ae146b1060ec4844afc393161c6237bd85a7/Best-Practices/Security.md (tier 3).

| # | Rule | Source | Quote | Rationale | Kind |
|---|---|---|---|---|---|
| S1 | Always use PSCredential for credentials/passwords | Best-Practices/Security.md | Always use PSCredential for credentials/passwords | Avoid plaintext passwords | opinion |
| S2 | Never store a password in a plain string or accept one as a parameter | Best-Practices/Security.md | You must avoid storing the password in a plain string object | History/screen-scraper exposure | opinion |
| S3 | Take PSCredential as a parameter; never call Get-Credential inside a function | Best-Practices/Security.md | you should always take PSCredentials as a parameter (and never call Get-Credential within your function) | Lets users reuse credentials | opinion |
| S4 | Use the Credential attribute like built-in commands | Best-Practices/Security.md | Furthermore, you should use the Credential attribute as the built-in commands do | Secure prompt when a username is passed | opinion |
| S5 | At-rest credentials: Export-CliXml / ConvertFrom-SecureString | Best-Practices/Security.md | For credentials that need to be saved to disk, serialize the credential object using Export-CliXml to protect the password value. | DPAPI/AES protected storage | opinion |

## P. Best Practices — Language, Interop and .NET (version targeting)

Source: https://raw.githubusercontent.com/PoshCode/PowerShellPracticeAndStyle/d1c6ae146b1060ec4844afc393161c6237bd85a7/Best-Practices/Language-Interop-and-.NET.md (tier 3).

| # | Rule | Source | Quote | Rationale | Kind |
|---|---|---|---|---|---|
| L1 | VER-01: write for the lowest version you can | Best-Practices/Language-Interop-and-.NET.md | As a rule, write for the lowest PowerShell version that you can, especially with scripts that you plan to share with others. | Compatibility | opinion |
| L2 | VER-02: declare the version with #Requires | Best-Practices/Language-Interop-and-.NET.md | make sure you specify the version of PowerShell you wrote for by using an appropriate #requires statement: | Prevents running on wrong version (see about_Requires) | opinion |
| L3 | Modules declare minimum version in manifest PowerShellVersion | Best-Practices/Language-Interop-and-.NET.md | When a module uses specific cmdlets or syntax that is only present on a specific minimum version of PowerShell in the module manifest ps1d file. | Manifest key PowerShellVersion | opinion |

## Q. Best Practices — Metadata, Versioning and Packaging (STUB)

Source: https://raw.githubusercontent.com/PoshCode/PowerShellPracticeAndStyle/d1c6ae146b1060ec4844afc393161c6237bd85a7/Best-Practices/Metadata-Versioning-and-Packaging.md (tier 3). Whole file is one TODO line — no packaging rules admissible from the guide; use about_Module_Manifests and the Gallery pages instead.

## R. Best Practices — Writing Parameter Blocks

Source: https://raw.githubusercontent.com/PoshCode/PowerShellPracticeAndStyle/d1c6ae146b1060ec4844afc393161c6237bd85a7/Best-Practices/Writing-Parameter-Blocks.md (tier 3). Lists the guide's help-registration requirement and parameter-block rules.

| # | Rule | Source | Quote | Rationale | Kind |
|---|---|---|---|---|---|
| W1 | Every script/function has a comment-based help block; block comment recommended | Best-Practices/Writing-Parameter-Blocks.md | For every script and function you should have a comment-based help block (we recommend using a block comment). | Discoverability | opinion |
| W2 | Help must provide .SYNOPSIS and/or .DESCRIPTION to register | Best-Practices/Writing-Parameter-Blocks.md | In order for it to register as help, you must provide a .SYNOPSIS and/or .DESCRIPTION | Guide's own registration requirement | opinion |
| W3 | Always provide at least one example | Best-Practices/Writing-Parameter-Blocks.md | You should also always provide at least one example (even if your function doesn't take parameters) | Examples show output/behaviour | opinion |
| W4 | Document every parameter briefly (above the parameter or .PARAMETER) | Best-Practices/Writing-Parameter-Blocks.md | You should always provide at least a brief explanation of each parameter, what its expected or allowed values are, etc. | Keep docs in sync | opinion |
| W5 | Use CmdletBinding; it adds common parameters and -? support | Best-Practices/Writing-Parameter-Blocks.md | CmdletBinding makes functions and scripts behave like the built-in commands, adding support for the "common" output parameters like -Verbose and -ErrorAction and supporting -? for help. | Third live source on -? (see conflict row D15/M12); guide says CmdletBinding enables -? | opinion |
| W6 | Pick a DefaultParameterSetName when using ParameterSetName | Best-Practices/Writing-Parameter-Blocks.md | If you have more than one ParameterSetName on your parameters, you should specify one of them as the DefaultParameterSetName in the CmdletBinding. | Predictable binding | opinion |
| W7 | State-changing commands add SupportsShouldProcess | Best-Practices/Writing-Parameter-Blocks.md | If you write a command that changes state, you should probably add SupportsShouldProcess to your CmdletBinding. | Enables -WhatIf/-Confirm via $PSCmdlet.ShouldProcess/ShouldContinue | opinion |
| W8 | Strongly type parameters; name credentials $Credential | Best-Practices/Writing-Parameter-Blocks.md | You should strongly type parameters | Early validation, fewer injection issues | opinion |
| W9 | Switch parameters have no default values; treat as boolean | Best-Practices/Writing-Parameter-Blocks.md | Switch parameters should not be given default values. They should always default to false. | No tri-state switches | opinion |

## S. What is NOT in the guide (checked against the fetched files)

- Best-Practices/Naming-Conventions.md → two TODO lines only (issues #36, #23).
- Best-Practices/Metadata-Versioning-and-Packaging.md → single TODO line ('Write how-to for PowerShellGet').
- The guide publishes no PSScriptAnalyzer settings file and no manifest key checklist; use the
  Microsoft Learn pages and (SA-2 leg) the PSScriptAnalyzer docs/Rules listing instead.
