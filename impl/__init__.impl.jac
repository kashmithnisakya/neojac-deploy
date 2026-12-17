impl main(args: list[str] | None = None) -> int {
    words = args if args is not None else sys.argv[1:];
    try {
        return command(words);
    } except DeployError as e {
        sys.stdout.flush();
        sys.stderr.write(f"neojac-deploy: {e}\n");
        return 1;
    }
}

impl command(words: list[str]) -> int {
    if words == ["local"] {
        make_local();
        return 0;
    }
    if words == ["local", "--delete"] {
        remove_local();
        return 0;
    }
    if len(words) in (1, 2) and words[0] in ("up", "plan", "down") {
        if not os.path.exists("jac.toml") {
            raise DeployError("there is no jac.toml here: run this at the project's root");
        }
        with open("jac.toml", encoding="utf-8") as f {
            target = read_target(f.read(), words[1] if len(words) == 2 else "");
        }
        if words[0] == "down" {
            bring_down(target);
        } else {
            bring_up(target, dry=words[0] == "plan");
        }
        return 0;
    }
    if words in (["help"], ["--help"], ["-h"]) {
        print(USAGE);
        return 0;
    }
    sys.stderr.write(USAGE + "\n");
    return 2;
}
