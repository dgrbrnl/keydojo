# The README's GIF: vhs assets/demo/demo.tape (from the repo's root)
Output assets/demo.gif

Set Shell "bash"
Set FontSize 17
Set Width 1180
Set Height 660
Set Padding 12
Set Theme "TokyoNight"
Set TypingSpeed 140ms
Set Framerate 20

Hide
Type "nvim --clean -u assets/demo/init.lua" Enter
Sleep 1.5s
Type ":Demo" Enter
Sleep 600ms
Show

# a new topic: its lesson card
Sleep 3.5s
Enter
# new to you: watch the shortest way first, step by step
Sleep 2.4s
Screenshot assets/demo/watch.png
Sleep 3.1s
# your turn, a longer way
Type "bcwslow"
Escape
Sleep 3.5s
Screenshot assets/demo/result.png
# replay yours, step by step
Type "p"
Sleep 3.3s
Screenshot assets/demo/replay.png
Sleep 2.7s
Enter
# a word move: a hint shows where the keys take you
Sleep 1s
Type " h"
Sleep 2.6s
Screenshot assets/demo/hint.png
Type "3w"
Sleep 2.5s
Enter
# the end: what next
Sleep 3.5s
Screenshot assets/demo/end.png
