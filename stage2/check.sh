#!/bin/bash
# check.sh: verify the Stage 2 compiler. For each test program in
# tests/, run it three ways and require byte-for-byte agreement:
#   1. direct Python interpreter
#   2. direct seed interpreter
#   3. compiled executable (built by the Python compiler AND by
#      the seed compiler; both executables must match too)
# The outputs and the exit codes must all match. The two compiled
# ELFs must also be byte-identical to each other.
# Run from ~/workspace/ipsum/stage2/.
# Usage: ./check.sh [test-name ...]
# With no names it runs every tests/*.ipsum.
set -u
cd "$(dirname "$0")"
PASS=0
FAIL=0
FAILED=""
# The compiler's scratch files. Remove them before each compile so
# no stale file from an earlier test leaks into the next one.
SCRATCH="lines.json pos.json words.json line.json len.json codelen.json tmp.json codes.json qbytes.json qlen.json inner.json suffix.json suffixpieces.json suffixwords.json condword.json targetword.json countflag.json condcodes.json loopn.json loopstart.json a.json b.json q.json rel.json rest.json nwords.json totallen.json textbase.json dbl.json datalen.json offset.json table.json word.json wordlen.json ifhead.json ifheadrest.json iftrans.json ifcond.json ifval.json ifvalrest.json iftranswords.json ifrest.json iffirst.json iftransw.json ifdone.json ifpos.json iftransstart.json iflen.json ifchecksize.json ifdataaddr.json ifprefixaddr.json iflineaddr.json iflinelen.json ifdiff1.json ifdiff2.json ifcondfirst.json ifcondlen.json comment.json skipflag.json readname.json savelines.json readstack.json readtop.json subaddrs.json subdepth.json subreg.json subfound.json subreg2.json subaddr.json subaddr1.json subaddr2.json subaddr3.json subaddr4.json subaddr5.json subaddr6.json subaddr7.json subaddr8.json subaddr9.json subaddr10.json subaddr11.json subaddr12.json subaddr13.json subaddr14.json subaddr15.json subaddr16.json subaddr17.json subaddr18.json subaddr19.json subaddr20.json runlist.json submain1.elf subtemp1.bin subpos1.json substart1.json save-ifcond1.json save-ifval1.json save-ifcondlen1.json save-comment1.json save-skipflag1.json save-loopstart1.json save-loopn1.json save-condword1.json save-targetword1.json submain2.elf subtemp2.bin subpos2.json substart2.json save-ifcond2.json save-ifval2.json save-ifcondlen2.json save-comment2.json save-skipflag2.json save-loopstart2.json save-loopn2.json save-condword2.json save-targetword2.json submain3.elf subtemp3.bin subpos3.json substart3.json save-ifcond3.json save-ifval3.json save-ifcondlen3.json save-comment3.json save-skipflag3.json save-loopstart3.json save-loopn3.json save-condword3.json save-targetword3.json submain4.elf subtemp4.bin subpos4.json substart4.json save-ifcond4.json save-ifval4.json save-ifcondlen4.json save-comment4.json save-skipflag4.json save-loopstart4.json save-loopn4.json save-condword4.json save-targetword4.json submain5.elf subtemp5.bin subpos5.json substart5.json save-ifcond5.json save-ifval5.json save-ifcondlen5.json save-comment5.json save-skipflag5.json save-loopstart5.json save-loopn5.json save-condword5.json save-targetword5.json submain6.elf subtemp6.bin subpos6.json substart6.json save-ifcond6.json save-ifval6.json save-ifcondlen6.json save-comment6.json save-skipflag6.json save-loopstart6.json save-loopn6.json save-condword6.json save-targetword6.json submain7.elf subtemp7.bin subpos7.json substart7.json save-ifcond7.json save-ifval7.json save-ifcondlen7.json save-comment7.json save-skipflag7.json save-loopstart7.json save-loopn7.json save-condword7.json save-targetword7.json submain8.elf subtemp8.bin subpos8.json substart8.json save-ifcond8.json save-ifval8.json save-ifcondlen8.json save-comment8.json save-skipflag8.json save-loopstart8.json save-loopn8.json save-condword8.json save-targetword8.json submain9.elf subtemp9.bin subpos9.json substart9.json save-ifcond9.json save-ifval9.json save-ifcondlen9.json save-comment9.json save-skipflag9.json save-loopstart9.json save-loopn9.json save-condword9.json save-targetword9.json submain10.elf subtemp10.bin subpos10.json substart10.json save-ifcond10.json save-ifval10.json save-ifcondlen10.json save-comment10.json save-skipflag10.json save-loopstart10.json save-loopn10.json save-condword10.json save-targetword10.json submain11.elf subtemp11.bin subpos11.json substart11.json save-ifcond11.json save-ifval11.json save-ifcondlen11.json save-comment11.json save-skipflag11.json save-loopstart11.json save-loopn11.json save-condword11.json save-targetword11.json submain12.elf subtemp12.bin subpos12.json substart12.json save-ifcond12.json save-ifval12.json save-ifcondlen12.json save-comment12.json save-skipflag12.json save-loopstart12.json save-loopn12.json save-condword12.json save-targetword12.json submain13.elf subtemp13.bin subpos13.json substart13.json save-ifcond13.json save-ifval13.json save-ifcondlen13.json save-comment13.json save-skipflag13.json save-loopstart13.json save-loopn13.json save-condword13.json save-targetword13.json submain14.elf subtemp14.bin subpos14.json substart14.json save-ifcond14.json save-ifval14.json save-ifcondlen14.json save-comment14.json save-skipflag14.json save-loopstart14.json save-loopn14.json save-condword14.json save-targetword14.json submain15.elf subtemp15.bin subpos15.json substart15.json save-ifcond15.json save-ifval15.json save-ifcondlen15.json save-comment15.json save-skipflag15.json save-loopstart15.json save-loopn15.json save-condword15.json save-targetword15.json submain16.elf subtemp16.bin subpos16.json substart16.json save-ifcond16.json save-ifval16.json save-ifcondlen16.json save-comment16.json save-skipflag16.json save-loopstart16.json save-loopn16.json save-condword16.json save-targetword16.json submain17.elf subtemp17.bin subpos17.json substart17.json save-ifcond17.json save-ifval17.json save-ifcondlen17.json save-comment17.json save-skipflag17.json save-loopstart17.json save-loopn17.json save-condword17.json save-targetword17.json submain18.elf subtemp18.bin subpos18.json substart18.json save-ifcond18.json save-ifval18.json save-ifcondlen18.json save-comment18.json save-skipflag18.json save-loopstart18.json save-loopn18.json save-condword18.json save-targetword18.json submain19.elf subtemp19.bin subpos19.json substart19.json save-ifcond19.json save-ifval19.json save-ifcondlen19.json save-comment19.json save-skipflag19.json save-loopstart19.json save-loopn19.json save-condword19.json save-targetword19.json submain20.elf subtemp20.bin subpos20.json substart20.json save-ifcond20.json save-ifval20.json save-ifcondlen20.json save-comment20.json save-skipflag20.json save-loopstart20.json save-loopn20.json save-condword20.json save-targetword20.json ifdepth.json istransfile.json isdispatch.json ifcalldone.json iftranscodes.json readnamecodes.json sublen.json subrel.json main1.elf ifpos1.json iftransstart1.json loopstart1.json loopn1.json condword1.json targetword1.json main2.elf ifpos2.json iftransstart2.json loopstart2.json loopn2.json condword2.json targetword2.json main3.elf ifpos3.json iftransstart3.json loopstart3.json loopn3.json condword3.json targetword3.json main4.elf ifpos4.json iftransstart4.json loopstart4.json loopn4.json condword4.json targetword4.json main5.elf ifpos5.json iftransstart5.json loopstart5.json loopn5.json condword5.json targetword5.json main6.elf ifpos6.json iftransstart6.json loopstart6.json loopn6.json condword6.json targetword6.json main7.elf ifpos7.json iftransstart7.json loopstart7.json loopn7.json condword7.json targetword7.json main8.elf ifpos8.json iftransstart8.json loopstart8.json loopn8.json condword8.json targetword8.json main9.elf ifpos9.json iftransstart9.json loopstart9.json loopn9.json condword9.json targetword9.json main10.elf ifpos10.json iftransstart10.json loopstart10.json loopn10.json condword10.json targetword10.json main11.elf ifpos11.json iftransstart11.json loopstart11.json loopn11.json condword11.json targetword11.json main12.elf ifpos12.json iftransstart12.json loopstart12.json loopn12.json condword12.json targetword12.json main13.elf ifpos13.json iftransstart13.json loopstart13.json loopn13.json condword13.json targetword13.json main14.elf ifpos14.json iftransstart14.json loopstart14.json loopn14.json condword14.json targetword14.json main15.elf ifpos15.json iftransstart15.json loopstart15.json loopn15.json condword15.json targetword15.json main16.elf ifpos16.json iftransstart16.json loopstart16.json loopn16.json condword16.json targetword16.json main17.elf ifpos17.json iftransstart17.json loopstart17.json loopn17.json condword17.json targetword17.json main18.elf ifpos18.json iftransstart18.json loopstart18.json loopn18.json condword18.json targetword18.json main19.elf ifpos19.json iftransstart19.json loopstart19.json loopn19.json condword19.json targetword19.json main20.elf ifpos20.json iftransstart20.json loopstart20.json loopn20.json condword20.json targetword20.json main.elf ifbody.bin out.elf"
clean() {
    rm -f $SCRATCH target.ipsum
}
run_one() {
    local name="$1"
    local testfile="tests/$name.ipsum"
    clean
    cp "$testfile" target.ipsum
    # A test may Read a .t file (tests/$name.t): copy it next to the
    # target so the seed's relative paths find it, for every run.
    # A nested Read needs its own file too (tests/$name-*.t).
    [ -f "tests/$name.t" ] && cp "tests/$name.t" .
    for extra in tests/$name-*.t; do [ -f "$extra" ] && cp "$extra" .; done
    # 1. Direct Python.
    timeout 20 python3 ../ipsum.py target.ipsum > /tmp/check-py.out 2>&1
    local pycode=$?
    # 2. Direct seed.
    timeout 20 ../seed/ipsum target.ipsum > /tmp/check-seed.out 2>&1
    local seedcode=$?
    # 3a. Compile with the Python compiler, run the executable.
    timeout 30 python3 ../ipsum.py compiler.ipsum > /tmp/check-pycomp.log 2>&1
    cp out.elf /tmp/check-py.elf
    timeout 10 ./out.elf > /tmp/check-exepy.out 2>&1
    local exepycode=$?
    # 3b. Compile with the seed compiler, run the executable.
    clean
    cp "$testfile" target.ipsum
    [ -f "tests/$name.t" ] && cp "tests/$name.t" .
    for extra in tests/$name-*.t; do [ -f "$extra" ] && cp "$extra" .; done
    timeout 90 ../seed/ipsum compiler.ipsum > /tmp/check-seedcomp.log 2>&1
    cp out.elf /tmp/check-seed.elf
    timeout 10 ./out.elf > /tmp/check-exeseed.out 2>&1
    local exeseedcode=$?
    # Compare outputs and exit codes.
    local ok=1
    cmp -s /tmp/check-py.out /tmp/check-seed.out || ok=0
    cmp -s /tmp/check-py.out /tmp/check-exepy.out || ok=0
    cmp -s /tmp/check-py.out /tmp/check-exeseed.out || ok=0
    [ "$pycode" = "$seedcode" ] && [ "$pycode" = "$exepycode" ] && [ "$pycode" = "$exeseedcode" ] || ok=0
    cmp -s /tmp/check-py.elf /tmp/check-seed.elf || ok=0
    if [ "$ok" = 1 ]; then
        echo "PASS $name"
        PASS=$((PASS+1))
    else
        echo "FAIL $name (py=$pycode seed=$seedcode exepy=$exepycode exeseed=$exeseedcode)"
        echo "  direct python:"; head -5 /tmp/check-py.out | sed 's/^/    /'
        echo "  direct seed:"; head -5 /tmp/check-seed.out | sed 's/^/    /'
        echo "  compiled (python compiler):"; head -5 /tmp/check-exepy.out | sed 's/^/    /'
        echo "  compiled (seed compiler):"; head -5 /tmp/check-exeseed.out | sed 's/^/    /'
        cmp -s /tmp/check-py.elf /tmp/check-seed.elf || echo "  ELFs differ"
        FAIL=$((FAIL+1))
        FAILED="$FAILED $name"
    fi
    clean
    rm -f "$name.t" $name-*.t
}
if [ $# -gt 0 ]; then
    for n in "$@"; do
        run_one "$n"
    done
else
    for f in tests/*.ipsum; do
        n=$(basename "$f" .ipsum)
        run_one "$n"
    done
fi
echo "$PASS passed, $FAIL failed"
if [ "$FAIL" != 0 ]; then
    echo "Failed:$FAILED"
    exit 1
fi
exit 0
