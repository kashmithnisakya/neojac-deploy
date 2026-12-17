"""The shop's service: a list of notes that is kept, and a greeting from the environment."""
import os;

node Note {
    has text: str;
}

def:pub add(text: str) -> list[str];
def:pub notes -> list[str];
def:pub greeting -> str;
