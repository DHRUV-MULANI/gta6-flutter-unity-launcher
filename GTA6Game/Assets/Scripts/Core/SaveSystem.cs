using System;
using System.IO;
using System.Security.Cryptography;
using System.Text;
using UnityEngine;

namespace GTA6.Core
{
    [Serializable]
    public class SaveData
    {
        public int version = 1;
        public string missionId = "none";
        public int money = 500;
        public int wantedStars;
        public float playerX;
        public float playerY;
        public float playerZ;
        public int weaponId;
        public int vehicleId;
        public string savedAtUtc;
    }

    /// <summary>
    /// Encrypted save slots. The key is derived from a compiled-in obfuscation
    /// pepper plus the device identifier. This raises the bar against casual
    /// editing; it is NOT a security boundary on a device the player controls.
    /// </summary>
    public sealed class SaveSystem
    {
        // Hardcoded obfuscation material, matching the launcher's approach.
        // Do not put real secrets here: anything in the APK can be extracted.
        private const string Pepper = "gta6-ready-now-save-v1";
        private const int Iterations = 120000;

        private readonly string directory;

        public SaveSystem()
        {
            directory = Path.Combine(Application.persistentDataPath, "saves");
            Directory.CreateDirectory(directory);
        }

        private string PathFor(int slot)
        {
            if (slot < 1 || slot > 3) throw new ArgumentOutOfRangeException("slot");
            return Path.Combine(directory, "gta6_slot_" + slot + ".dat");
        }

        private byte[] DeriveKey()
        {
            string device = SystemInfo.deviceUniqueIdentifier ?? "unknown-device";
            using (var derive = new Rfc2898DeriveBytes(Pepper + device, Encoding.UTF8.GetBytes("gta6-salt-v1"), Iterations))
            {
                return derive.GetBytes(32);
            }
        }

        public void Save(int slot, SaveData data)
        {
            data.savedAtUtc = DateTime.UtcNow.ToString("o");
            string json = JsonUtility.ToJson(data);
            byte[] plain = Encoding.UTF8.GetBytes(json);
            byte[] iv = new byte[16];
            using (var rng = RandomNumberGenerator.Create()) rng.GetBytes(iv);

            byte[] cipher;
            using (var aes = Aes.Create())
            {
                aes.Key = DeriveKey();
                aes.IV = iv;
                aes.Mode = CipherMode.CBC;
                aes.Padding = PaddingMode.PKCS7;
                using (var encrypt = aes.CreateEncryptor())
                using (var stream = new MemoryStream())
                {
                    stream.Write(iv, 0, iv.Length);
                    using (var crypto = new CryptoStream(stream, encrypt, CryptoStreamMode.Write))
                    {
                        crypto.Write(plain, 0, plain.Length);
                        crypto.FlushFinalBlock();
                    }
                    cipher = stream.ToArray();
                }
            }
            File.WriteAllBytes(PathFor(slot), cipher);
        }

        public SaveData Load(int slot)
        {
            string path = PathFor(slot);
            if (!File.Exists(path)) return new SaveData();
            try
            {
                byte[] raw = File.ReadAllBytes(path);
                if (raw.Length <= 16) return new SaveData();
                var iv = new byte[16];
                Array.Copy(raw, iv, 16);
                using (var aes = Aes.Create())
                {
                    aes.Key = DeriveKey();
                    aes.IV = iv;
                    aes.Mode = CipherMode.CBC;
                    aes.Padding = PaddingMode.PKCS7;
                    using (var decrypt = aes.CreateDecryptor())
                    using (var stream = new MemoryStream(raw, 16, raw.Length - 16))
                    using (var crypto = new CryptoStream(stream, decrypt, CryptoStreamMode.Read))
                    using (var reader = new StreamReader(crypto, Encoding.UTF8))
                    {
                        return JsonUtility.FromJson<SaveData>(reader.ReadToEnd()) ?? new SaveData();
                    }
                }
            }
            catch (Exception error)
            {
                Debug.LogWarning("Save slot " + slot + " could not be decrypted: " + error.Message);
                return new SaveData();
            }
        }

        public bool HasSave(int slot) => File.Exists(PathFor(slot));

        /// <summary>Removes a slot so New Game can start from a clean state.</summary>
        public void Clear(int slot)
        {
            string path = PathFor(slot);
            if (File.Exists(path)) File.Delete(path);
        }
    }
}
