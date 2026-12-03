using CMS.Business.Security;
using Xunit;

namespace CMS.Tests.Unit.Security;

public sealed class PasswordHasherTests
{
    private readonly Pbkdf2PasswordHasher _hasher = new();

    [Fact]
    public void HashAndVerify_ValidPassword_ReturnsTrue()
    {
        var hash = _hasher.HashPassword("Cms@12345");
        Assert.StartsWith("PBKDF2-SHA256$600000$", hash);
        Assert.True(_hasher.VerifyPassword("Cms@12345", hash));
        Assert.False(_hasher.VerifyPassword("Wrong@123", hash));
    }

    [Fact]
    public void VerifyPassword_PlaceholderHash_ReturnsFalse()
    {
        Assert.False(_hasher.VerifyPassword("Cms@12345", "PBKDF2-SHA256$600000$DEV_SEED_SALT_ROTATE_ME$DEV_SEED_HASH_PLACEHOLDER"));
    }

    [Fact]
    public void HashOpaqueToken_IsDeterministicHex()
    {
        var h1 = _hasher.HashOpaqueToken("sample-token");
        var h2 = _hasher.HashOpaqueToken("sample-token");
        Assert.Equal(64, h1.Length);
        Assert.Equal(h1, h2);
    }
}
