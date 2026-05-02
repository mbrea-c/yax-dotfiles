{ __findFile, ... }:
{
  den.hosts.x86_64-linux.nixframe = {
    users = {
      manuel = {
        classes = [ "homeManager" ];
      };
    };
  };

  den.aspects.nixframe = {
    includes = [
      <nixframe-hardware>
      <kiln/personal-linux-host>

      <kiln/ollama>
    ];
  };
}
