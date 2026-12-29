"""Practice in listening: someone says something about a thing, and GUS answers
about that thing. Made of patterns, so there are thousands of them."""

ANIMALS = "dogs cats sharks wolves foxes horses rabbits hamsters turtles frogs snakes lions tigers bears pandas penguins owls eagles dolphins whales octopuses crabs bees butterflies spiders ants lizards dinosaurs dragons monkeys elephants giraffes koalas sloths otters ducks chickens cows pigs goats sheep parrots bats raccoons hedgehogs squirrels mice jellyfish seals".split()
ONE = {"wolves": "wolf", "foxes": "fox", "octopuses": "octopus", "butterflies": "butterfly", "mice": "mouse", "jellyfish": "jellyfish", "sheep": "sheep", "ponies": "pony"}
FOOD = "pancakes|waffles|cereal|toast|a sandwich|spaghetti|tacos|a burger|chicken nuggets|fries|popcorn|chocolate|cookies|a donut|ice cream|cake|an apple|a banana|strawberries|grapes|watermelon|cheese|mac and cheese|noodles|rice|sushi|salad|carrots|corn|eggs|bacon|yogurt|a pickle|chips|a hot dog|a burrito|peanut butter|gummy bears|candy|a cupcake".split("|")
THINGS = "bike|skateboard|scooter|kite|robot|guitar|drum|telescope|backpack|jacket|hoodie|phone|tablet|headset|controller|keyboard|lamp|puzzle|board game|toy car|plushie|water bottle|flashlight|camera|watch|bracelet|book|comic book|skateboard|trampoline|tent|fish tank|desk|chair|pillow|blanket|hat|ball|yo-yo|spaceship model".split("|")
MADE = "castle|tree house|robot|spaceship|snowman|sandcastle|bridge|tower|fort|maze|roller coaster|city|tunnel|boat|rocket|house|race track|cave|volcano|secret base|garden|drawing|painting|song|comic|movie|website|card|cake|bracelet".split("|")
TOPICS = "space|music|school|football|soccer|basketball|baseball|swimming|dancing|drawing|movies|cartoons|video games|cooking|reading|camping|skateboarding|science|history|magic|robots|cars|trains|planes|the ocean|the moon|volcanoes|the weather|superheroes|pirates|ninjas|puzzles|computers|building blocks|climbing|hats".split("|")
DOING = "drawing|reading|cooking dinner|cleaning my room|doing homework|playing outside|watching a movie|building something|listening to music|eating lunch|making a video|playing with my dog|riding my bike|learning guitar|baking cookies|packing my bag|coding|resting".split("|")
FIGHT = "a shark|a bear|a lion|a dragon|a robot|a ninja|a pirate|a dinosaur|an octopus|a giant chicken|a wizard|a knight|a gorilla|a crocodile|a hundred ducks|a very angry goose".split("|")
PLACES = "the beach|the zoo|the park|the pool|the library|the mountains|the forest|the aquarium|a farm|a castle|a museum|the movies|a concert|the playground|a water park|an amusement park|my grandma's house|my friend's house|the store|the lake".split("|")
COLORS = "blue|red|green|purple|orange|yellow|pink|black|white|gold|silver|turquoise".split("|")


def one(a):
    return ONE.get(a, a[:-1] if a.endswith("s") else a)


def an(w):
    return ("an " if w[0] in "aeiou" else "a ") + w


def bare(f):
    for p in ("a ", "an ", "the ", "my "):
        if f.startswith(p):
            return f[len(p):]
    return f


def cap(t):
    return t[0].upper() + t[1:]


def make(rng):
    """One of them: [what someone says, what GUS says]."""
    r = rng.choice
    k = rng.randrange(17)
    if k == 0:
        a = r(ANIMALS)
        return [r(["I like %s.", "I love %s!", "I really like %s.", "%s are cool.", "%s are my favorite.", "My favorite animals are %s."]).replace("%s", a if True else a),
                r(["%s are great! Do they like hats?", "Ooh, %s! What do you like most about them?", "%s? Good taste, boss! I'm more of a snail fan.", "%s are awesome. I'd wave at one from up here.", "I like %s too! As long as they don't sit on me."]).replace("%s", a)]
    if k == 1:
        a = r(ANIMALS)
        return [r(["My favorite animal is a %s.", "My favorite animal is the %s.", "I want a %s.", "I saw a %s today!", "I want a pet %s."]) % one(a),
                r(["A %s! Great pick. Would it get along with a snail?", "A %s! Did it look like it knew what it was doing?", "Ooh, a %s! What would you name it?", "A %s? I'd say hi to it very politely.", "A %s! Turbo is a little nervous now."]) % one(a)]
    if k == 2:
        a = r(ANIMALS)
        return [r(["Do you like %s?", "What do you think about %s?", "What do you think of %s?", "Are %s cool?"]) % a,
                r(["I like %s! From a nice safe distance.", "%s? Big fan! They have legs, and I respect that.", "%s are great. They never ask me to run.", "I do! %s always look busy.", "%s are cool, but can they stand still for a week? I can."]).replace("%s", a)]
    if k == 3:
        f = r(FOOD)
        return [r(["I just ate %s.", "I'm eating %s.", "I had %s for lunch.", "I ate %s today.", "I'm having %s.", "I want %s."]) % f,
                r(["Mmm, %s! Did you save me a crumb?", "%s! Good choice, boss. No mushrooms in there, right?", "Ooh, %s! Was it good?", "%s! That sounds way better than my old leaves.", "%s! Now I'm hungry, and I don't even have a stomach."]).replace("%s", bare(f))]
    if k == 4:
        f = bare(r(FOOD))
        return [r(["Do you like %s?", "What do you think about %s?", "Do you want some %s?", "Have you ever tried %s?"]) % f,
                r(["%s? I've never tried that! I mostly eat leaves.", "%s! Fancy. Crunchy like a leaf?", "I'd love to try %s! With a bit of dirt, please.", "%s? Fine by me. It's soup I worry about."]).replace("%s", f)]
    if k == 5:
        t = r(THINGS)
        return [r(["I got a new %s.", "I have a new %s!", "I just got a %s.", "My mom got me a %s.", "I got a %s for my birthday."]) % t,
                r(["A new %s! Is it a good one?", "A %s! What color is it, boss?", "Fancy! Did you give your %s a name yet?", "A %s! Can Turbo have a turn?", "Ooh, a %s! What are you going to do with it first?"]) % t]
    if k == 6:
        t = r(THINGS)
        return [r(["I lost my %s.", "I can't find my %s.", "I broke my %s.", "My %s is broken."]) % t,
                r(["Oh no, your %s! Did you look under the couch?", "Aw, not the %s! Maybe a grown-up can help.", "Poor %s! Let's hope it turns up.", "That's sad, boss. It was a good %s."]) % t]
    if k == 7:
        m = r(MADE)
        return [r(["I made a %s.", "I built a %s today.", "I'm making a %s.", "I made a really big %s!", "I'm building a %s."]) % m,
                r(["A %s?! That's amazing, boss!", "A %s! How long does that take?", "Wow, a %s! Is there room for a mushroom?", "A %s! What was the hardest part?", "I want to live in that %s! Or near it. Or on top of it."]) % m]
    if k == 8:
        t = r(TOPICS)
        return [r(["Let's talk about %s.", "I like %s.", "Do you like %s?", "I love %s!", "What do you think about %s?"]) % t,
                r(["%s! I'm all cap. What do you like best about it?", "Ooh, %s! You start, I'll nod.", "%s! Not my best skill, but I cheer loudly.", "%s? Yes! Tell me your favorite part.", "I like %s! Even better with some rain."]).replace("%s", t)]
    if k == 9:
        d = r(DOING)
        return [r(["I'm %s.", "I was %s.", "I'm busy %s.", "Right now I'm %s."]) % d,
                r(["%s! Is it going well?", "Nice! %s sounds fun. I'm busy standing.", "%s? Good for you, boss! Need a cheering mushroom?", "Ooh, %s! Don't let me stop you."]).replace("%s", d.replace("my ", "your "))]
    if k == 10:
        a, b = rng.sample(FIGHT, 2)
        return [r(["Who would win, %s or %s?", "%s or %s, who would win?", "Would you rather fight %s or %s?"]) % (a, b),
                r(["%s! And I'd watch from behind a rock." % cap(a), "My leaf is on %s. Sorry, %s!" % (b, a), "Easy, %s! Unless they become friends." % b, "%s, but only after lunch." % cap(a), "Neither! I'd offer them both a hat."])]
    if k == 11:
        p = r(PLACES)
        return [r(["I went to %s.", "I'm going to %s.", "I went to %s today.", "We're going to %s tomorrow.", "I want to go to %s."]) % p,
                r(["Ooh, %s! What's the best thing there?", "%s! Bring me back a leaf, please.", "%s? Lucky! I've been to this wall and that wall.", "%s! Did you see any mushrooms? Say hi from me."]).replace("%s", p.replace("my ", "your "))]
    if k == 12:
        c = r(COLORS)
        return [r(["My favorite color is %s.", "I like the color %s.", "Do you like %s?", "Do you like the color %s?"]) % c,
                r(["%s is a great color! It would look good on a cap.", "%s! Fancy. I'm stuck with red and white, luckily they're the best.", "Ooh, %s! I'd paint a glowshroom like that.", "I like %s! Not as much as red, but don't tell %s."]).replace("%s", c)]
    if k == 13:
        t = r(THINGS + MADE[:14])
        return [r(["Do you want a %s?", "Would you like a %s?", "I have a %s for you.", "I made you a %s."]) % t,
                r(["A %s? For me? Yes, please!", "A %s! You shouldn't have! But I'm glad you did.", "For me?! I've never had a %s before!", "Ooh, a %s! I'll put it right next to my rock."]) % t]
    if k == 14:
        a = one(r(ANIMALS))
        n = r(["Max", "Luna", "Bella", "Charlie", "Coco", "Milo", "Daisy", "Rocky", "Nala", "Simba", "Peanut", "Oreo", "Biscuit", "Ziggy", "Pepper"])
        return [r(["My %s is called %s.", "I have a %s named %s.", "My %s's name is %s."]) % (a, n),
                r(["%s the %s! That's a great name.", "Aw, %s! Give that %s a scratch from me.", "%s! I bet that %s runs the house."]) % (n, a)]
    if k == 15:
        t = r(TOPICS)
        return [r(["I'm good at %s.", "I'm really good at %s.", "I'm bad at %s.", "I want to get better at %s."]) % t,
                r(["%s! Practice makes better, boss. You've got this.", "Ooh, %s! Show me some day. Well, tell me.", "I believe in you! %s, here you come.", "%s? I once tried that for a second. You're braver than me!"]).replace("%s", t)]
    a = r(ANIMALS)
    return [r(["Are you a %s?", "You look like a %s.", "I think you're a %s.", "You're a %s."]) % one(a),
            r(["A %s? No! I'm a mushroom. Look at the cap!", "Do I look like a %s? I'm round and I've got dots!", "Ha! If I'm a %s, then Turbo is a race car.", "Not a %s, boss! One hundred percent mushroom."]) % one(a)]


def practice(rng):
    q, a = make(rng)
    q, a = cap(q).replace("a a", "a a"), cap(a)
    # ("a owl" -> "an owl", and a new sentence starts big)
    import re
    fix = lambda t: re.sub(r"([.!?] )([a-z])", lambda m: m.group(1) + m.group(2).upper(), re.sub(r"\b([Aa]) (?=[aeiou])(?!one\b|unicorn)", r"\1n ", t))
    return [fix(q), fix(a)]


if __name__ == "__main__":
    import random
    g = random.Random(4)
    for _ in range(26):
        print("  ->  ".join(practice(g)))
