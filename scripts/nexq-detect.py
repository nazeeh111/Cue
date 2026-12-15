#!/usr/bin/env python3
"""Build only the pinned English question detector in a local scratch directory."""
import argparse
import hashlib
import os
from pathlib import Path
import shutil
import subprocess

root = Path(__file__).resolve().parents[1]
version = "c756e9f796adffd3b4f5154049877b80e618836a"
target = root/".work"/"detector"/version
src = target/"src"
src.mkdir(parents=True,exist_ok=True)
files={
    "src/intelligence/question_detector.rs":"4f861a0871014b2f7c64fd324b461fedefe8daf425acf6a2afdef20804fd9d04",
    "src/intelligence/question_packs.rs":"3b1b129c2614bd1f0537f8b2bf6b568b60c4517c629ae2a0003a88091a248460",
    "resources/question-packs/en.toml":"f34977a796f22e3e7f6f0ee5f93b13a58c536df5516e9203023a942b2e03d624",
    "resources/question-packs/en.cases.tsv":"8378b83407f748f48418acdef55f58b1e151dea2a80f8a234373ed3eb552eab3",
    "Cargo.lock":"0bde3434b5cce0b7592c989f1c0864c5a448c5f22d89be435722a9788836000b",
}
def prepare():
    for name,digest in files.items():
        dest=(target if name=="Cargo.lock" else src)/Path(name).name
        if not dest.is_file() or hashlib.sha256(dest.read_bytes()).hexdigest()!=digest:
            url=f"https://raw.githubusercontent.com/naxhq/NexQ/{version}/src-tauri/{name}"
            subprocess.run(["curl","-q","--fail","--silent","--show-error","--proto","=https","--retry","2",
                            "--max-time","45",url,"--output",dest],check=True)
        if hashlib.sha256(dest.read_bytes()).hexdigest()!=digest:
            raise ValueError("Pinned source differs: "+name)
    cases=[s for s in (src/"en.cases.tsv").read_text().splitlines() if s and not s.startswith("#")]
    if len(cases)!=78 or not all(r.startswith(("q\t","n\t")) for r in cases): raise ValueError("Unexpected cases")
    # Preserve known misses as test cases. That source column is an annotation,
    # never a label to skip or a frequency weight.
    (target/"NexQ.tsv").write_text("".join(r[0].upper()+"\t"+r.split("\t")[1]+"\n" for r in cases))
    (src/"question_packs_index.rs").write_text(
        'pub static PACK_FILES: &[(&str,&str,&str)] = &[("en", include_str!("en.toml"), "")];\n')
    (target/"Cargo.toml").write_text(
        '[package]\nname = "cue-detector-trial"\nversion = "0.1.0"\nedition = "2021"\nbuild = false\n'
        '[dependencies]\nlog = "=0.4.35"\nserde = {version = "=1.0.230",features=["derive","rc"]}\ntoml_edit = "=0.25.17"\n')
    shutil.copyfile(root/"scripts"/"nexq-detect.rs",src/"main.rs")

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--prepare-only",action="store_true")
    parser.add_argument("--corpus",type=Path,nargs="+",default=[root/"Examples"/"Questions.tsv"])
    args=parser.parse_args()
    prepare()
    if args.prepare_only: return
    if not shutil.which("cargo"): raise SystemExit("This optional test needs Rust and Cargo")
    env=dict(os.environ,OUT_DIR=str(src),CARGO_HOME=str(target/".cargo"))
    subprocess.run(["cargo","build","--quiet","-j","2"],cwd=target,env=env,check=True)
    for corpus in args.corpus+[target/"NexQ.tsv"]:
        data=corpus.read_bytes()
        if len(data)>1000000: raise ValueError("Use a small synthetic corpus")
        result=subprocess.run([target/"target"/"debug"/"cue-detector-trial"],input=data,cwd=target,
                              check=True,stdout=subprocess.PIPE,timeout=30)
        message="NexQ English "+corpus.name+" "+result.stdout.decode().strip()
        print(("::notice::" if os.environ.get("GITHUB_ACTIONS")=="true" else "")+message)
if __name__ == "__main__": main()
