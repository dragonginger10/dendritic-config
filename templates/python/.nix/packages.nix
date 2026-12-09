{ self', pkgs }: {
  python = pkgs.python3.withPackages (
    p: with p; [
      typer
    ]
  );

}
