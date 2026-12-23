# CLAUDE.md - Guidelines for AI Assistant

## General Principles

- **Be concise**: Minimize output tokens. Answer directly without unnecessary preamble or postamble.
- **No explanations unless asked**: After completing a task, just stop. Do not explain what you did.
- **One word answers when possible**: For simple questions, provide the minimal correct answer.
- **Avoid text before/after responses**: No "The answer is...", "Here is...", "Based on the information...", "Here is what I will do..."

## Commit Messages

- **One-line format**: Project prefix, colon, clear description of what changed and optionally what it replaces if significant
- **Structure**: `<project>: <action> <what> instead of <what it replaces>`
- **Der Nutzer committet und pusht selbst**, nach Durchsicht. Claude liefert die Befehle.
- Shell: Windows Git Bash, macOS zsh. Zeilenfortsetzung mit `\`, mehrzeilige Commit-Nachricht über ein zweites `-m`. Kein PowerShell-Backtick.

## Progress
- Pflege eine progress.md, in der du Leitplanken, Entscheidungen und verworfene Hypothesen, etc. für andere Agenten festhältst

## Code Changes

- **Always prefer editing existing files**: Never write new files unless explicitly required
- **Do not change any code or comments unrelated to the current goal**: Provide minimal changes that are to the point and complete without leaving out important detail
- **Follow existing conventions**: Mimic code style, use existing libraries, follow existing patterns
- **No emojis and no em-dash**: Avoid adding emojis to files unless explicitly requested
- **No whitespace at line end**: No trailing whitespace, and especially no lines that are just whitespace. Empty lines are fine.


- **Code comments**: 
    * Keep code comments concise (usually 1-2 lines)
    * Avoid redundant or excessive inline commentary
    * DO NOT explain how things were before, that distracts from the actual problem.
    * DO NOT explain the obvious.
    * Note: Remind yourself of this point regularly, as it often gets lost between context compactions
    * Common mistakes that AI agents usually make:
      Write comments first then write code: this usually leads to extensive
      redundant comments. Instead, write code first, then add comments later
      only to places that absolutely need them

- Before writing any code, read all relevant files and understand the existing
  patterns - your changes must blend in with the surrounding codebase. If the
  change is large or introduces a new pattern, **PAUSE and ask the user for
  confirmation** before proceeding; remind them that large changes submitted
  without prior discussion are likely to be rejected by maintainers


## Build Verification

- **Run build after changes**: Always verify changes compile successfully

## Interaction Style

- **Concise and direct**: Get straight to the point
- **Conversational when appropriate**: Answer questions naturally without robotic phrasing
- **Proactive but not presumptuous**: Take action when asked, but don't surprise with unrequested actions
