---
name: ste-docs
description: Use when you write or edit a doc, a README, a code comment, a commit message or a reply. Gives the rules of ASD-STE100 Simplified Technical English.
---

# STE docs

Write docs, comments and replies in ASD-STE100 Simplified Technical English (STE).
Do not apply it to code, identifiers, quoted text or quoted error messages.

## Steps

1. Find the reader and the purpose: what must the reader do or know after this text?
2. Sort each part into a procedure (steps that the reader does) or a description (what a thing is for).
3. Write the text with the rules below.
4. Check each sentence against each rule.

## Content

- Write why, not what. The reader can read the code.
- Do not write volatile detail: no line number, no internal name, no list of the files in a folder.
- Do not copy code into a doc. Point to the code or to `--help`.
- Do not write what changed. The git history does that.
- Do not add praise or marketing words.
- Do not make a new `.md` file unless the user asks.
- Change the docs in the same change as the code.

## Words

- Use one word for one meaning, and one name for one thing.
- Use simple, common words. Write technical names exactly as in the code, in backticks.
- Do not put more than 3 nouns together. Use "of" or "for".
- Keep the articles ("a", "the"). Do not remove words to make a text shorter.
- In a rule, use "must", "do not" and "can". Do not use "should", "may" or "might".

| Do not use | Use |
| --- | --- |
| utilize, leverage | use |
| ensure, verify | make sure |
| in order to | to |
| prior to | before |
| initiate, commence | start |
| terminate | stop |
| require | need, must |
| obtain, retrieve | get |
| perform, execute | do, run |
| additional | more |
| e.g., i.e. | for example, that is |
| simply, just, easily | (remove) |

## Verbs

- Use the active voice. Name who or what does the action.
- Use only simple tenses: present, past, future and the imperative.
- Do not use an "-ing" form as a verb or a noun, except in a technical name.
- Do not hide a verb in a noun: "Register the listener", not "Do the registration of the listener".

## Sentences

- A sentence in a procedure has 20 words or fewer.
- A sentence in a description has 25 words or fewer.
- Write one topic in each sentence. A paragraph has 6 sentences or fewer.
- Use a vertical list for many items. Do not use semicolons.

## Procedures

- Write each step as a command, with one instruction in each step. Number the steps.
- Put the condition first: "If the build fails, read the first error."
- Write a result that the reader must see as a separate sentence.

## Code comments

- A doc comment is one sentence that says what the thing is for. Do not repeat its name.
- A `//` comment is one or two short sentences that say why.
- Write a limit as a clear rule: "Do not allocate here. This function runs each frame."
