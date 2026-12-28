#!/usr/bin/env python3
"""(patch 2, not in the game yet) Is a name gibberish? Tried out here first.

The rule: 5 letters or less is always fine; so is a name with a real word or a
real first or last name in it (4 letters or more: NameGa); so is one that
sounds like a word (namo, Zorvex): how often its letters stand next to each
other in real words, how long it goes without a vowel. The rest is gibberish.
Numbers that stand for letters count as them (P1CKL3S).

Needs numpy, and these lists next to it (not kept here, only for making and
trying it): words.txt (first20hours/google-10000-english, usa-no-swears),
names.txt and fam.txt (SecLists Usernames/Names: names, familynames-usa-top1000),
first.txt (dominictarr/random-name), nick.txt (SecLists
xato-net-10-million-usernames-dup). Run it in the folder with the lists.
With --big: a list of 150,000 names and words (sur.zip: the US Census' 2010
surnames, www2.census.gov/topics/genealogy/2010surnames/names.zip, free for
everyone), 1.2 MB, 0.4 MB zipped (the user said up to 4 MB is fine): a name
made of two or more of them put together (MoonFox) is fine, and so is one with
a long enough part that's one. As strict as before, a bit better at mashing:
85.5% and 85.1% of 4,000 random and 4,000 mashed ones caught, 3.0% of 12,000
usernames stopped (at 1).
TODO in the game: keyboard rows (qwertyui) count as gibberish too; words from a
list that may be shipped (dwyl/english-words: Unlicense) instead of words.txt.
"""
import math,random,re,collections,numpy as np
rd=lambda f:[w.strip().lower() for w in open(f,errors='replace') if re.fullmatch('[A-Za-z]+',w.strip())]
W=rd('words.txt'); N=rd('names.txt')+rd('fam.txt')+rd('first.txt')
words={w for w in W if len(w)>=4}|{w for w in N if len(w)>=4}
train=list(words)+[w for w in W if len(w)==3]
V=set('aeiouy')
B=collections.Counter(); U=collections.Counter()
for w in train:
    s='^'+w+'$'
    for a,b in zip(s,s[1:]): B[a+b]+=1; U[a]+=1
bp=lambda a: math.log((B[a]+2)/(U[a[0]]+2*28))
def feats(s):
    q='^'+s+'$'; p=sorted(bp(q[i:i+2]) for i in range(len(q)-1)); n=len(s)
    run=max(len(r) for r in re.split('[aeiouy]+',s)); vrun=max(len(r) for r in re.split('[^aeiouy]+',s))
    v=sum(c in V for c in s)/n
    return [np.mean(p),np.mean(p[:3]),min(run,6),min(vrun,5),v,abs(v-.4)]
LEET=str.maketrans('4310578','aeiostb')
def forms(name):
    n=name.lower(); a=re.sub('[^a-z]','',n); b=re.sub('[^a-z]','',n.translate(LEET)); return {a,b} if a else {b}
has=lambda s: any(s[i:j] in words for i in range(len(s)) for j in range(i+4,len(s)+1))
random.seed(5); rows=["qwertyuiop","asdfghjkl","zxcvbnm"]
def mash(n):
    out=''; r=random.choice(rows); i=random.randrange(len(r))
    for _ in range(n):
        if random.random()<.25: r=random.choice(rows)
        i=max(0,min(len(r)-1,i+random.choice([-3,-2,-1,1,2,3]))); out+=r[i]
    return out
rnd=lambda k:[''.join(random.choice('abcdefghijklmnopqrstuvwxyz') for _ in range(random.randint(6,12))) for _ in range(k)]
msh=lambda k:[mash(random.randint(6,12)) for _ in range(k)]
nick=[l.strip() for l in open('nick.txt',errors='replace')]; nick=[x for x in nick if len(x)<=12 and 6<=len(re.sub('[^A-Za-z]','',x))]; random.shuffle(nick)
tr=[max(forms(x),key=len) for x in nick[:30000]]; good=[w for w in train if len(w)>=6]+[x for x in tr if len(x)>=6][:15000]
bad=rnd(9000)+msh(9000)
X=np.array([feats(x) for x in good+bad]); y=np.array([0]*len(good)+[1]*len(bad),float); m,s=X.mean(0),X.std(0); Z=np.c_[(X-m)/s,np.ones(len(X))]; w=np.zeros(Z.shape[1])
for _ in range(400): p=1/(1+np.exp(-Z@w)); w-=1.0*(Z.T@(p-y))/len(y)
sc=lambda t: float(np.r_[(np.array(feats(t))-m)/s,1]@w)
def gib(name,T):
    f=forms(name)
    if max(len(x) for x in f)<=5: return False
    return all(not has(x) and (len(x)<=5 or sc(x)>T) for x in f)
def big_list():
    import csv,io,zipfile
    z=zipfile.ZipFile('sur.zip'); f=[x for x in z.namelist() if x.endswith('.csv')][0]
    sur=[r[0].lower() for r in csv.reader(io.TextIOWrapper(z.open(f))) if r and r[0].isalpha()][1:]
    return set([w_ for w_ in dict.fromkeys(W+N+sur) if len(w_)>=3][:150000])
def pieces(s,S):
    "made of listed names and words only, put together"
    ok=[True]+[False]*len(s)
    for j in range(3,len(s)+1): ok[j]=any(ok[i] and s[i:j] in S for i in range(0,j-2))
    return ok[-1]
def gib_big(name,T,S,common=set(W)):
    f=forms(name)
    if max(len(x) for x in f)<=5: return False
    def known(s):
        n=len(s)
        return pieces(s,S) or any(s[i:j] in common and j-i>=5 or (s[i:j] in S and j-i>=5 or s[i:j] in common) and (j-i)*2>=n for i in range(n) for j in range(i+4,n+1))
    return all(not known(x) and (len(x)<=5 or sc(x)>T) for x in f)
if __name__=='__main__':
    import sys
    if '--big' in sys.argv:
        S=big_list(); gib=lambda x,T: gib_big(x,T,S)
    test=nick[30000:42000]; r,k=rnd(4000),msh(4000)
    for T in (0,1,1.5,2,2.5): print(T,'random %.1f%%'%(100*np.mean([gib(x,T) for x in r])),'mashing %.1f%%'%(100*np.mean([gib(x,T) for x in k])),'nicknames stopped %.2f%%'%(100*np.mean([gib(x,T) for x in test])))
    T=1.5; st=[x for x in test if gib(x,T)]; print(len(test),'nicknames, stopped e.g.:',' '.join(st[:45]))
    for x in ["uagsiscsjg","NameGa","namo","spiritB","EntityVR","Pickles","FIN","BOBBY","asdfghjk","qwertyui","hjkdfsgh","P1CKL3S","Zorvex","Kaelith","xXSh4dowXx","SKIBIDI","JMANCURLY","STYLEDSNAIL","fjdksla","Bonkolo","gtagplayer","dfgdfgdfg","aaaaaaaa","Tyrzynx"]: print(x,'NO' if gib(x,T) else 'ok','%.1f'%max(sc(q) for q in forms(x)),end=' | ')
