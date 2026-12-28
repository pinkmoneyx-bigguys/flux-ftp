# Changelog

All notable changes to Flux FTP. Versions follow [semantic versioning](https://semver.org); releases are tagged
`v<version>` on GitHub.

## [1.0.0]

The first public release: an FTP and SFTP client in the look of Flux, where you see every file crossing over.

### Files

- **Folders are merged.** Sending a folder over one of the same name adds new files, replaces changed ones and leaves
  everything else alone. Before anything is replaced you see how many files are new, changed and identical, and decide
  for all of them or file by file.
- **Nothing is lost halfway.** What replaces a file is uploaded under a temporary name and takes its place, with the
  same permissions, once it has arrived whole.
- **Folder trees**, comparison of the two sides, and browsing both in step.
- **Editing on the server**: a saved file is offered for upload.
- **Search** on the server and on the computer, filters for what is neither shown nor sent, and permissions for whole
  folders.

### Servers

- **FTP, FTPS and SFTP**, with passwords, key files, SSH agents and Pageant. Windows keeps the passwords.
- **Tabs**: several servers at once, each with its own folders.
- **A server list** with folders, colors, notes and bookmarks, and an import from FileZilla.
- SOCKS5 and HTTP proxies, active and passive mode, and a log with commands of your own.

### Transfers

- **You see where files are going**: a wave between the computer and the server shows progress and speed.
- **The queue** can be paused, reordered and limited in speed, survives a restart, and can turn the computer off at the
  end.

### The program

- **Nine languages**, in the program and in its installer; a dark and a light theme; motion that can be turned off.
- **Updates**: Flux FTP tells you about a newer version and installs it. The check can be turned off.
- An installer that needs no administrator rights, and a portable build.
