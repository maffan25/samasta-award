# Samasta Award — Top of Member

| File | Fungsi |
|---|---|
| `index.html` | Menu Vote dan Ranking (untuk anggota) |
| `admin.html` | Panel admin |
| `usul.html` | Form kandidat, dibuka lewat QR |
| `config.js` | Sambungan ke Supabase |
| `supabase.sql` | Database (dijalankan sekali di Supabase, **jangan diunggah ke GitHub**) |

## Coba dulu (mode demo)
Buka `index.html`. Kode pemilih: `DEMO01`, `DEMO02`, `DEMO03`. Admin tanpa password.
Di mode demo data hanya ada di browser itu, jadi belum bisa dipakai bersama.

## Online-kan
1. Buat project di supabase.com.
2. Buka **SQL Editor**, tempel isi `supabase.sql`, lalu **Run**.
3. **Project Settings → API**: salin Project URL dan kunci *anon public* ke `config.js`. Jangan pernah memakai kunci `service_role`.
4. Unggah semua file **kecuali `supabase.sql`** (termasuk folder `assets`) ke GitHub, lalu import di Vercel. Tanpa build, langsung Deploy.

## Urutan pakai
1. `alamatmu.vercel.app/admin.html` → **Kementerian/Biro**: isi daftar unit.
2. **Pengaturan**: atur batas waktu. Kalau mau kejutan, matikan "Ranking boleh dilihat".
3. **QR Usulan**: unduh QR, bagikan ke tiap unit.
4. **Kandidat**: periksa kiriman. Hapus kandidat = unit itu bisa mengirim ulang.
5. **Pemilih**: tempel nama anggota, kirim kode ke masing-masing lewat tombol "Salin pesan".

## Catatan
- **Admin tanpa password:** siapa pun yang tahu alamat web bisa membuka `admin.html`, melihat kode pemilih, dan mengubah atau menghapus data.
- QR berlaku untuk semua unit; siapa pun yang punya tautannya bisa memilih unit yang belum mengirim. Bagikan hanya ke penanggung jawab unit, dan periksa hasilnya.
- Admin melihat siapa yang sudah memilih, tidak melihat pilihannya di panel (tetapi pemilik akun Supabase bisa melihatnya di tabel).
- Foto paling keren: PNG setengah badan tanpa latar.
