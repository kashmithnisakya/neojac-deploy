"""Running other programs: the ones a person sees, printed first, and the quiet ones that only ask."""
import os;
import shlex;
import shutil;
import subprocess;
import sys;

obj Answer {
    has code: int,
        out: str,
        err: str;
}

obj Shell {
    has dry: bool = False;

    def step(text: str);
    def say(text: str);
    def show(args: list[str]);
    def run(args: list[str], failed: str);
    def take(args: list[str], failed: str) -> str;
}

def ask(args: list[str]) -> Answer;
def need(program: str, why: str);
