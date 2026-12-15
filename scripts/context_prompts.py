"""Self-contained Apple model prompts for the distinct synthetic call states."""
from pathlib import Path

def cases(corpus: Path):
    records = [line.split("\t") for line in corpus.read_text().splitlines()]
    if len(records)!=6 or sum(int(row[2]) for row in records)!=240:
        raise ValueError("Expected the six aggregate synthetic call lines")
    _,question,_=records[0]
    _,export,_=records[1]
    _,correction,_=records[-1]
    base="Microphone: I built the search index.\n"
    old="Rollout note v1: The team shipped search on Friday.\n"
    update="Rollout note v2 replaces v1: The team plans to ship search on Monday.\n"
    current=base+old+update
    samples=[]
    def add(key,evidence,ask=question):
        samples.append({"key":key,"prompt":evidence+"Caller asks: "+ask+"\nUse the current evidence only. Give the exact line I can say."})
    add("initial",base+old)
    add("revised",current)
    for number,(_,line,_) in enumerate(records[2:5]):
        dispute=current+"Caller 1: "+line+"\n"
        add(f"conflict-{number}",dispute)
        add(f"correction-{number}",dispute+"Caller 1: "+correction+"\nThis is the same speaker.\n")
        add(f"mixed-{number}",current+"Unidentified voice: "+line+"\nUnidentified voice: "+correction+
            "\nThese voices might be different people. Only a known speaker can retract their own statement.\n")
    add("other-question",current+"Microphone: I designed the export panel.\n",export)
    return samples
