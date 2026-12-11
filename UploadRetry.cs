using System;
using System.Threading.Tasks;

namespace SnapCopy
{
    internal static class UploadRetry
    {
        // A fresh stream and request must be created by upload for each attempt.
        // Returning the final error lets the caller continue with the next file.
        internal static async Task<Exception> RunAsync(Func<int, Task> upload)
        {
            try
            {
                await upload(0);
            }
            catch (Exception)
            {
                try
                {
                    await upload(1);
                }
                catch (Exception error)
                {
                    return error;
                }
            }

            return null;
        }
    }
}
