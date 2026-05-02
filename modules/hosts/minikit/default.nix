{ __findFile, ... }:
{
  den.hosts.x86_64-linux.minikit = {
    users = {
      manuel = {
        classes = [ "homeManager" ];
      };
    };
  };

  den.aspects.minikit = {
    includes = [
      <minikit-hardware>
      <kiln/personal-linux-host>
    ];
  };
}
