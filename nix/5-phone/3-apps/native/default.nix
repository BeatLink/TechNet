# Native applications
#
# Applications installed into the phone's own closure and run against its hardware directly.
#
{
    imports = [
        ./camera.nix
        ./phone.nix
        ./sms.nix
        ./x-budget.nix
        ./x-fitness.nix
        ./x-media-tracker.nix
        ./x-tasks.nix
    ];
}
