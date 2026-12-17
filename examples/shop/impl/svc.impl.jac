impl add(text: str) -> list[str] {
    root.shared ++> Note(text=text);
    return notes();
}

impl notes -> list[str] {
    return [n.text for n in [root.shared --> [?:Note]]];
}

impl greeting -> str {
    return os.environ.get("SHOP_GREETING", "no greeting is set");
}
