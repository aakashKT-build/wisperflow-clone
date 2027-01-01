import Foundation

var failures = 0
func check(_ input: String, _ expected: String) {
    let output = TextFormat.apply(input)
    if output != expected { failures += 1; print("FAIL: \(input)\n  got:      \(output)\n  expected: \(expected)") }
}
func unchanged(_ text: String) { check(text, text) }

// Lists, including text the speech model really produced.
check("Here are the steps: 1. Open the settings, 2. Remove the app with the minus button, 3. Add it back from applications, 4. Clicked on...",
      "Here are the steps:\n1. Open the settings\n2. Remove the app with the minus button\n3. Add it back from applications\n4. Clicked on")
check("Sure, here are the steps: one open system settings from the setup window, two, select murma and remove it with the minus button, three, add it back with plus from applications, and check the switches on. Four, click done in the setup window.",
      "Sure, here are the steps:\n1. Open system settings from the setup window\n2. Select murma and remove it with the minus button\n3. Add it back with plus from applications, and check the switches on\n4. Click done in the setup window")
check("My list is, number 1, finish the report, number 2, send the email, and number 3. Book the flight.",
      "My list is:\n1. Finish the report\n2. Send the email\n3. Book the flight")
check("Step 1, open the door, step two, walk inside.", "1. Open the door\n2. Walk inside")
check("One. Buy milk. Two. Call mom.", "1. Buy milk\n2. Call mom")
check("So we need to buy number one milk, number two bread and number three eggs.",
      "So we need to buy:\n1. Milk\n2. Bread\n3. Eggs")
check("We need to buy number 1, milk, number 2, bread.", "We need to buy:\n1. Milk\n2. Bread")
unchanged("So we need to buy number one milk, bread...")
unchanged("He is number one and she is number two.")
unchanged("The number one reason is cost, number two is time, number three is risk.")
unchanged("I have one dog, two cats and three birds at home.")
check("One bread to wool, three oil...", "1. Bread\n2. Wool\n3. Oil")
check("One bread, two wool, three oil, for soap, five tea.", "1. Bread\n2. Wool\n3. Oil\n4. Soap\n5. Tea")
check("Things to buy: one bread, two wool, three oil.", "Things to buy:\n1. Bread\n2. Wool\n3. Oil")
unchanged("One of us has to go to work, three stay.")
unchanged("One way to do it is to wait.")
unchanged("We have one cook, two drivers, three guards.")
unchanged("1, 2, 3, go!")
unchanged("We met at one, then two people left, and three stayed...")
unchanged("Version 1.5 is out, 2.0 is next, 3.0 is later.")
unchanged("One, I think we should wait.")
unchanged("")

// Quotes
check("My friend Marko said, «Hi Nina, how are you?»", "My friend Marko said, \"Hi Nina, how are you?\"")
check("My friend Marco said, hi Nina, how are you?", "My friend Marco said, \"Hi Nina, how are you?\"")
check("My friend Marco said hi, Nina, how are you?", "My friend Marco said, \"Hi, Nina, how are you?\"")
check("She asked, can we move the meeting to Friday? I told her yes.",
      "She asked, \"Can we move the meeting to Friday?\" I told her yes.")
check("He said, yes. She said, no.", "He said, \"Yes.\" She said, \"No.\"")
unchanged("He said he is running late today.")
unchanged("She said hi to me.")
unchanged("As I said, we should go.")
unchanged("That said, it works.")
unchanged("He said, however, that it works.")
unchanged("He said, \"Already quoted.\"")

if failures > 0 { exit(1) }
print("PASS: lists and direct speech are formatted, other text is unchanged")
