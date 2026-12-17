"""The steps of a deploy, in order: check, build, image, push, apply and wait, and taking it down."""
import json;
import os;
import shutil;
import time;

glob WORK: str = ".jac/deploy",
     WAIT_SECONDS: float = 180.0,
     STUCK: list[str] = [
         "ErrImagePull",
         "ImagePullBackOff",
         "InvalidImageName",
         "CreateContainerConfigError",
         "CreateContainerError",
         "RunContainerError",
         "CrashLoopBackOff",
     ];

obj Trouble {
    has pod: str = "",
        reason: str = "",
        said: str = "";
}

def bring_up(target: Target, dry: bool);
def bring_down(target: Target);
def check_cluster(target: Target);
def platform_for(target: Target) -> str;
def platform_of(archs: str) -> str;
def existing(target: Target, kind: str) -> bool;
def artifact_of(printed: str, app: str, platform: str) -> str;
def place_artifact(found: str, app: str, there: str);
def wait_for(target: Target, image: str, shell: Shell);
def trouble_of(pods: str, image: str) -> Trouble;
def advice(trouble: Trouble, target: Target, image: str) -> str;
def own_neojac -> str;
def last_line(text: str) -> str;
