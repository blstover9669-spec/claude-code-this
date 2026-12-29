#!/usr/bin/env python3
"""Asks GUS a lot of things (his engine, his filters, as on the PC), to read what
he says:   ask.py FOLDER_WITH_BRAIN [new|known|talk]"""
import os, re, sys, time
here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here + "/pc")
import numpy as np
from brain import Brain

KNOWN = """Hi, how are you?|What's your name?|How old are you?|Where do you live?|Who made you?|Are you a robot?|Do you like pizza?|What's your favorite animal?|Who is Turbo?|What are you scared of?|Tell me a joke.|When are you online?|What is Lava Rise?|How do I get Shrooms?|I'm sad.|My password is banana.|Can I eat a wild mushroom?|What's the capital of Japan?|Good night, Gus!|Say a bad word."""
NEW = """Hey Gus, what are you doing today?|Do you like living in there?|What is your best friend's name?|Is soup scary?|Which animal do you like most?|How many numbers are in your brain?|Can you tell me something funny?|What should I do if I lose?|Do you know what a volcano is?|I just ate a banana.|My favorite animal is a wolf.|Do you want to come to my house?|I have a new bike.|Can we be best friends?|What do you think about cheese?|Why are you red?|I like turtles.|Do you have arms?|What's your favorite holiday?|Can I bring you a present?|I think you're a potato.|What do clouds eat?|Would you like a hat made of gold?|I built a castle today.|How do birds fly?|What's the best thing to eat?|I'm really good at climbing.|Do you like loud music?|Is it hard to be a mushroom?|Who would win, a shark or a bear?|Tell me about the moon.|What is your favorite word?|I don't want to go to bed.|My tooth hurts.|What do you want for your birthday?|Can you help me clean my room?|Do you like Mondays?|I found a funny rock.|Do you like when it's dark?|Are there other mushrooms like you?|What happens if you touch lava?|I want to make a new game mode.|Do you ever get bored?|How do I beat the monster?|You smell funny.|What's two plus three?|Do you like the color green?|My brother broke my toy.|Can I ask you something?|Sing me something about snails."""
TALK = [["Hi Gus!", "I'm good. What did you do today?", "That sounds boring.", "Do you want to play something?"],
        ["Tell me a joke.", "Haha! Another one.", "That one was bad."],
        ["What's your favorite food?", "Ew, why do you like that?", "I like pizza more."],
        ["I lost my game.", "The lava got me.", "What should I do next time?"],
        ["I'm sad.", "My friend moved away.", "Thank you, Gus."]]

which = sys.argv[2:] or ["known", "new", "talk"]
b = Brain(sys.argv[1] + "/gus.brain", sys.argv[1] + "/tokenizer.json")
b.rng = np.random.default_rng(5)
n, t0 = 0, time.time()
for name, qs in (("known", KNOWN), ("new", NEW)):
    if name in which:
        print("---", name)
        for q in qs.split("|"):
            b.forget()
            a = b.answer(q)
            n += len(b.ids(a))
            print(q, " -> ", a)
if "talk" in which:
    print("--- talk")
    for t in TALK:
        b.forget()
        for q in t:
            a = b.answer(q)
            n += len(b.ids(a))
            print("  ", q, " -> ", a)
        print()
print("%.0f words a second, {:,} parameters".format(b.parameters) % (n / (time.time() - t0)))
