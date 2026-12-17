"""What a deploy writes: the image's Dockerfile, and the Kubernetes objects of the app as JSON."""
import json;
import re;

glob PORT: int = 8000;

def dockerfile(app: str) -> str;
def manifest(target: Target, image: str, platform: str) -> dict[str, any];
def manifest_text(target: Target, image: str, platform: str) -> str;
def variable(app: str, what: str) -> str;
