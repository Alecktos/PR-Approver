import Testing

@testable import PRApproverCore

struct RemoteAddressTests {
    @Test(arguments: [
        "https://github.com/example/app.git",
        "https://github.com/Example/App",
        "https://someone@github.com/example/app/",
        "git@github.com:example/app.git",
        "github.com:example/app",
        "ssh://git@github.com/example/app.git",
        "ssh://git@ssh.github.com:443/example/app.git",
        "git@github.com-work:example/app.git",
    ])
    func recognisesTheRepositoryOfAPR(remote: String) {
        #expect(RemoteAddress(remote)?.isRepository(of: .example()) == true)
    }

    @Test(arguments: [
        "git@github.com:someone/app.git",
        "git@github.com:example/app-docs.git",
        "git@gitlab.com:example/app.git",
        "https://notgithub.com/example/app",
        "/Users/someone/example/app",
        "",
    ])
    func leavesOtherRepositoriesAlone(remote: String) {
        #expect(RemoteAddress(remote)?.isRepository(of: .example()) != true)
    }
}
