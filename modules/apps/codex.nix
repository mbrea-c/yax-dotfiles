{ inputs, ... }:
{
  perSystem =
    { pkgs, ... }:
    {
      packages.codex-acp = pkgs.buildNpmPackage (finalAttrs: {
        pname = "codex-acp";
        version = "1.1.14";

        src = pkgs.fetchFromGitHub {
          owner = "agentclientprotocol";
          repo = "codex-acp";
          tag = "v${finalAttrs.version}";
          hash = "sha256-Mz4kxOvJPDp7R2H2wwTkPuuAICUJXxHdyFvtphOfD/M=";
        };

        npmDepsHash = "sha256-oST6ENGfWoa65Ts3RrmHUm5G+OgTQ/StptbnQzlJN/E=";

        meta = {
          description = "ACP adapter for the Codex CLI";
          homepage = "https://github.com/agentclientprotocol/codex-acp";
          changelog = "https://github.com/agentclientprotocol/codex-acp/releases/tag/v${finalAttrs.version}";
          license = pkgs.lib.licenses.asl20;
          mainProgram = "codex-acp";
        };
      });
    };

  kiln.codex.homeManager =
    { pkgs, ... }:
    {
      home.packages = [
        pkgs.codex
        inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.codex-acp
      ];
    };
}
