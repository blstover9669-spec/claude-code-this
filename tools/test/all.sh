#!/bin/bash
# Every self-test, four at a time (the longest first), each with its own save
# folder and no internet (only the computer's own inside network); then how many checks, and which are false.
#   tools/test/all.sh            all of them (about 80 s)
#   tools/test/all.sh vents,tv   only these
# Always false, and right so: MIRROR live_behind, live_far, live_looking_away;
# UNDERCAP hand_contact, hand_stuck_under.
cd "$(dirname "$0")/../../quest"; export G="${GODOT:-/opt/qtools/godot}" T="${T:-/tmp/shroomtest}" XR_RUNTIME_JSON=/nonexistent; mkdir -p "$T"; rm -f "$T"/t[0-9]*.log
go() { n=$1; o=$2; shift 2; h=$T/home$n; rm -rf "$h"; mkdir -p "$h"; XDG_DATA_HOME=$h XDG_CONFIG_HOME=$h timeout 150 unshare -n python3 -c 'import fcntl,os,socket,struct,sys; fcntl.ioctl(socket.socket(),0x8914,struct.pack("16sH14x",b"lo",0x41)); os.execvp(sys.argv[1],sys.argv[1:])' "$G" --headless --path . -- --selftest --only="$o" "$@" > "$T/t$n.log" 2>&1; c=$?; [ $c = 0 ] || echo "part $n ($o): exit $c"; }
export -f go; s=$(date +%s)
if [ -n "${1:-}" ]; then go 1 "$@"; else cat <<'Q' | xargs -P 4 -L 1 bash -c 'go "$@"' _
1 sim2
2 sim1
3 mine,shop,combo,hard,sword,xmas,rope,moves,console,budget,testing,desktop,net,id
4 vents,playfab,leaderboard,roles,tutorial,nonsaver,advmenu,nsvents,hammer,pickles,spirit,fin,steamvr,real
5 voice,horror,settings,devmenu,objphys,unbans,updatelock,updatelog,minetrap,notalone,hats,swim,craft,missing
6 realrope,realsound,realeat,realfuzz,fuzz,audio,signedin,testplace,og,cc,construction,mineisland,hollow
7 basics
8 tv,newmap,startload,onlinesave,services,pclogin,realpack
10 names,langs,tied,discord,gus,gusway
11 crowd
12 crowdrounds
9 xmas --xmas
Q
fi
echo "$(( $(date +%s) - s )) s"
python3 - "$T" <<'P'
import glob,json,re,sys
sec={}
for f in sorted(glob.glob(sys.argv[1]+'/t[0-9]*.log')):
    for l in open(f,errors='replace'):
        m=re.match(r'SELFTEST_(\w+) +(.*)',l)
        if m:
            try: sec[m.group(1)]=json.loads(m.group(2))
            except Exception: print('unreadable:',m.group(1),l[:160])
bad=[]; n=0
def walk(p,v):
    global n
    if isinstance(v,bool):
        n+=1
        if not v: bad.append(p)
    elif isinstance(v,dict): [walk(p+'.'+k,x) for k,x in v.items()]
    elif isinstance(v,list): [walk('%s[%d]'%(p,i),x) for i,x in enumerate(v)]
for k,v in sec.items(): walk(k,v)
print(len(sec),'sections,',n,'checks; false:',len(bad))
by={}
for q in bad: by.setdefault(q.split('.')[0],[]).append(q.split('.',1)[-1])
for k,v in by.items(): print('  ',k,v)
json.dump(sec,open(sys.argv[1]+'/all.json','w'))
P
grep -h "SCRIPT ERROR\|SHADER ERROR" -A2 "$T"/t[0-9]*.log | sort | uniq -c | sort -rn | head -12
