<!DOCTYPE html>
<html lang="id">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Reset Kata Sandi</title>
</head>
<body style="margin:0;padding:24px;background-color:#f4f7f6;font-family:Arial,Helvetica,sans-serif;color:#1e293b;">
    <table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="max-width:560px;margin:0 auto;background-color:#ffffff;border-radius:12px;border:1px solid #e2e8f0;overflow:hidden;">
        <tr>
            <td style="background-color:#16a34a;padding:24px;text-align:center;">
                <h1 style="margin:0;color:#ffffff;font-size:22px;letter-spacing:0.5px;">{{ config('app.name', 'OmahKas') }}</h1>
            </td>
        </tr>
        <tr>
            <td style="padding:28px 24px;">
                <p style="margin:0 0 16px;font-size:15px;line-height:1.6;">
                    Halo <strong>{{ $user->name }}</strong>,
                </p>
                <p style="margin:0 0 20px;font-size:15px;line-height:1.6;">
                    Kami menerima permintaan pengaturan ulang kata sandi untuk akun Anda. Masukkan kode verifikasi berikut di aplikasi untuk membuat kata sandi baru:
                </p>
                <div style="margin:24px 0;padding:18px;background-color:#f0fdf4;border:1px dashed #16a34a;border-radius:10px;text-align:center;">
                    <span style="font-size:28px;font-weight:700;letter-spacing:6px;color:#15803d;font-family:'Courier New',Courier,monospace;">
                        {{ $token }}
                    </span>
                </div>
                <p style="margin:0 0 12px;font-size:14px;line-height:1.6;color:#475569;">
                    Kode ini berlaku selama <strong>{{ $expiresInMinutes }} menit</strong> dan hanya dapat digunakan satu kali.
                </p>
                <p style="margin:0;font-size:13px;line-height:1.6;color:#64748b;">
                    Jika Anda tidak meminta pengaturan ulang kata sandi, Anda dapat mengabaikan email ini dengan aman.
                </p>
            </td>
        </tr>
        <tr>
            <td style="padding:16px 24px;background-color:#f8fafc;border-top:1px solid #e2e8f0;text-align:center;font-size:12px;color:#94a3b8;">
                &copy; {{ date('Y') }} {{ config('app.name', 'OmahKas') }}. Email ini dikirim secara otomatis, mohon tidak membalas.
            </td>
        </tr>
    </table>
</body>
</html>
