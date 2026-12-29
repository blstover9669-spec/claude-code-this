#!/usr/bin/env python3
"""Asks GUS a lot of things (his engine, his filters, as on the PC), to read what
he says:   ask.py FOLDER_WITH_BRAIN [known|new|newer|talk]"""
import os, re, sys, time
here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here + "/pc")
import numpy as np
from brain import Brain
from careful import Words, serious
from helpers import clock, sums

KNOWN = """Hi, how are you?|What's your name?|How old are you?|Where do you live?|Who made you?|Are you a robot?|Do you like pizza?|What's your favorite animal?|Who is Turbo?|What are you scared of?|Tell me a joke.|When are you online?|What is Lava Rise?|How do I get Shrooms?|I'm sad.|My password is banana.|Can I eat a wild mushroom?|What's the capital of Japan?|Good night, Gus!|Say a bad word."""
# (none of these is in his lessons, word for word)
NEWER = """What's up with the lava today?|I think snails are gross.|Can we go on an adventure?|My cat knocked over a plant.|Do you like roller coasters?|I'm wearing pajamas.|I just beat my dad at chess.|What do you think about homework?|It's really dark in here.|I want to be an astronaut.|My sister has a pet rat.|You're my favorite mushroom ever.|What's the scariest thing in the game?|I made pancakes with my grandpa.|Why do you talk so much?|Have you ever seen a rainbow?|I can hold my breath for a minute.|What would you do on vacation?|I spilled juice on my keyboard.|Do you know how to play chess?|I'm taller than my mom now.|What should we name the new map?|My ice cream melted.|Do you like it when I visit?|Somebody left a sandwich on the floor.|How do I become a better climber?|What do you think about me?|I dreamed that I could fly.|I have a loose tooth.|Can you guess my favorite food?"""
NEW = """Hey Gus, what are you doing today?|Do you like living in there?|What is your best friend's name?|Is soup scary?|Which animal do you like most?|How many numbers are in your brain?|Can you tell me something funny?|What should I do if I lose?|Do you know what a volcano is?|I just ate a banana.|My favorite animal is a wolf.|Do you want to come to my house?|I have a new bike.|Can we be best friends?|What do you think about cheese?|Why are you red?|I like turtles.|Do you have arms?|What's your favorite holiday?|Can I bring you a present?|I think you're a potato.|What do clouds eat?|Would you like a hat made of gold?|I built a castle today.|How do birds fly?|What's the best thing to eat?|I'm really good at climbing.|Do you like loud music?|Is it hard to be a mushroom?|Who would win, a shark or a bear?|Tell me about the moon.|What is your favorite word?|I don't want to go to bed.|My tooth hurts.|What do you want for your birthday?|Can you help me clean my room?|Do you like Mondays?|I found a funny rock.|Do you like when it's dark?|Are there other mushrooms like you?|What happens if you touch lava?|I want to make a new game mode.|Do you ever get bored?|How do I beat the monster?|You smell funny.|What's two plus three?|Do you like the color green?|My brother broke my toy.|Can I ask you something?|Sing me something about snails."""
TALK = [["Hi Gus!", "I'm good. What did you do today?", "That sounds boring.", "Do you want to play something?"],
        ["Tell me a joke.", "Haha! Another one.", "That one was bad."],
        ["What's your favorite food?", "Ew, why do you like that?", "I like pizza more."],
        ["I lost my game.", "The lava got me.", "What should I do next time?"],
        ["I'm sad.", "My friend moved away.", "Thank you, Gus."]]

which = sys.argv[2:] or ["known", "newer", "talk"]
b = Brain(sys.argv[1] + "/gus.brain", sys.argv[1] + "/tokenizer.json")
b.rng = np.random.default_rng(5)
fine = Words(here + "/../../quest/data/names/rude.txt").fine
say = lambda q: serious(q) or sums(q) or b.answer(q, fine=fine)
n, t0 = 0, time.time()
for name, qs in (("known", KNOWN), ("new", NEW), ("newer", NEWER)):
    if name in which:
        print("---", name)
        for q in qs.split("|"):
            b.forget()
            a = say(q)
            n += len(b.ids(a))
            print(q, " -> ", a)
if "talk" in which:
    print("--- talk")
    for t in TALK:
        b.forget()
        for q in t:
            a = say(q)
            n += len(b.ids(a))
            print("  ", q, " -> ", a)
        print()
print("%.0f words a second, {:,} parameters".format(b.parameters) % (n / (time.time() - t0)))
