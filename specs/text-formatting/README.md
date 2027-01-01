# Text formatting

[Product requirements](../../PRD.md)

## Status and scope

Implemented in `native/TextFormat.swift` on 2027-01-02. The speech model supplies words, punctuation and capitals, using the pauses it hears. This step runs on its text before delivery and adds numbered lists and quotation marks.

## Behavior

Turn counted items into a numbered list, one per line, with any introduction above it. Markers are the numbers one to twenty in words or digits, in order from one, at the start of a phrase, optionally after “number”, “step”, “point” or “item”. With “number”, a marker may also come mid-phrase, as in “we need to buy number one milk”. Two items need a pause after both numbers. With three or more, either the count opens the text or a sentence, or at least two markers need a pause or a sentence break. So “one bread, two wool, three oil” is a list, and “I have one dog, two cats, three birds” stays a sentence. The speech model can write “two” as “to” and “four” as “for”. Read that word as the missing number only when it is the only one between its two neighbors. The last item runs to the end of the dictation.

Put quotation marks around the sentence that follows “said,” “asked,” and similar verbs, or a greeting after “said”. Leave reported speech such as “he said he is late” alone. Only the first sentence of a quote is marked unless the speech model marked more.

Apart from counting words, including misheard ones, which become list numbers, never add, remove or reorder words.

## Decision

Use fixed rules. Apple’s on-device language model was tried on 2027-01-02 on macOS 27. It turned “I have one dog, two cats and three birds” into a list, put quotation marks around plain sentences, and took 0.3 to 1.3 seconds. It would also limit the feature to Macs with Apple Intelligence.

Keep these rules in Swift. Moving them to Blood, which owns speech recognition and transcript assembly, was considered and declined by the user on 2027-01-02.

## Verification

`tests/text-format/main.swift` covers lists, quotes and text that must stay unchanged, including output from the real speech model.
