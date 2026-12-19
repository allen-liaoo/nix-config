# To add a new user, add
# username = {
#   mutable = true;
#   password = "generated_password";
# };
# Then nixos-switch to create the user
# make this modification: password = "PLACEHOLDER";
# then the change is safe to commit (password won't be changed on nixos-switch besides the initial switch
{
  nixflix.jellyfin.users = {
    atina = {
      mutable = true;
      password = "PLACEHOLDER";
    };
    jim = {
      mutable = true;
      password = "PLACEHOLDER";
    };
  };
}
