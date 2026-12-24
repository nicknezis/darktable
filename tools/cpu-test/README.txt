darktable test version with AVX2 modules, for 64 bit Windows

This is an experiment, not a release. It uses its own settings and library in
the folder "test-data" and does not touch your installed darktable.

1. Unpack the whole zip file to a folder of its own, not to "Program Files".
2. Double-click cpu-test.cmd. It exports a test photo with and without the
   AVX2 modules, takes a few minutes and compares times and images. Please
   close other programs first and plug in your laptop.
3. Post the content of cpu-test-result.txt. It holds the name of your CPU, the
   memory size, the Windows version and the results, nothing else.
4. If you like, start darktable-test.cmd and edit some copies of your photos.
   Please tell us about crashes or wrong images.

Windows may warn about an unknown program, because this build is not signed.
To remove everything, delete the folder.
