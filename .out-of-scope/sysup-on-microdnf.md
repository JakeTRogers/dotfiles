# sysup on machines with only microdnf

`sysup` does not upgrade OS packages with `microdnf`. On a machine where that is
the only package manager, its `os` step is left out, with a line that says why.

## Why this is out of scope

`sysup` keeps a long-lived machine current. The machines with only microdnf are
containers made from minimal images, such as `rockylinux:10-minimal` and
`ubi10/ubi-minimal`. Their OS packages come from the image, so a Rebuild on a
newer image upgrades them, and an upgrade made inside the container is lost at
the next Rebuild. Workstations and Lab servers have `dnf`, `yum`, `zypper` or
`apt-get`.

microdnf also does not behave as `sysup` needs. `sysup` runs an upgrade without
`-y` and leaves it to the package manager to ask first. In throwaway containers
of the RHEL 9 and 10 families, microdnf 3.9 and 3.10 ask, but when standard input
is at its end they ask again without stopping, at full CPU. `sysup` would hang
where the other package managers fail. Support would need a check for a terminal
for this one package manager, on machines that are better rebuilt.

This is about `sysup` only. The Installer does support microdnf, because it has
to set up a new Dev container from whatever image it is given.

## Prior requests

- #247: "omz: sysup upgrades no OS packages on a machine with only microdnf"
