// Moderação das denúncias de reviews.
//
// Rodar na pasta backend/backend (usa o DATABASE_URL do .env):
//   node scripts/moderar.js listar            -> reviews com denúncias em aberto
//   node scripts/moderar.js restaurar <id>    -> denúncia improcedente: volta a mostrar a review
//   node scripts/moderar.js apagar <id>       -> review viola as regras: apaga a review
//   node scripts/moderar.js arquivar-usuario <id>  -> denúncias de perfil já analisadas
//
// Para reviews, <id> é o "ID da review" do e-mail/listagem; para perfis, o id do usuário.

const path = require('path');
require('dotenv').config({ path: path.join(__dirname, '..', '.env') });
const { Pool } = require('pg');

const pool = new Pool({
  connectionString: process.env.DATABASE_URL,
  ssl: process.env.DATABASE_SSL === 'false' ? false : { rejectUnauthorized: false },
});

async function listar() {
  const { rows } = await pool.query(`
    SELECT r.id, r.game_name, r.rating, r.review_text, r.hidden,
           u.id AS author_id, u.username AS author,
           COUNT(DISTINCT rr.reporter_id)::int AS reports,
           STRING_AGG(DISTINCT rr.reason, ', ') AS reasons,
           STRING_AGG(rr.details, ' | ') FILTER (WHERE rr.details IS NOT NULL) AS details,
           MAX(rr.created_at) AS last_report
    FROM review_reports rr
    JOIN reviews r ON r.id = rr.review_id
    JOIN users u ON u.id = r.user_id
    WHERE rr.resolved = false
    GROUP BY r.id, u.id
    ORDER BY r.hidden DESC, reports DESC, last_report DESC
  `);

  const users = await pool.query(`
    SELECT u.id, u.username,
           COUNT(DISTINCT rr.reporter_id)::int AS reports,
           STRING_AGG(DISTINCT rr.reason, ', ') AS reasons,
           STRING_AGG(DISTINCT rr.username_snapshot, ', ') AS names_reported,
           STRING_AGG(rr.details, ' | ') FILTER (WHERE rr.details IS NOT NULL) AS details
    FROM review_reports rr
    JOIN users u ON u.id = rr.reported_user_id
    WHERE rr.kind = 'user' AND rr.resolved = false
    GROUP BY u.id
    ORDER BY reports DESC
  `);

  if (rows.length === 0 && users.rows.length === 0) {
    console.log('Nenhuma denúncia em aberto.');
    return;
  }

  if (users.rows.length > 0) {
    console.log('==================== PERFIS DENUNCIADOS ====================');
    for (const u of users.rows) {
      console.log(`Usuário: ${u.username} (id ${u.id})   denúncias: ${u.reports}`);
      console.log(`Motivos: ${u.reasons}`);
      console.log(`Nome na época da denúncia: ${u.names_reported}`);
      if (u.details) console.log(`Detalhes: ${u.details}`);
      console.log('');
    }
    console.log('Depois de agir (ex.: trocar o nome no banco), marque como analisado:');
    console.log('  node scripts/moderar.js arquivar-usuario <id do usuário>');
    console.log('');
  }

  if (rows.length > 0) console.log('==================== REVIEWS DENUNCIADAS ====================');

  for (const r of rows) {
    console.log('------------------------------------------------------------');
    console.log(`ID da review: ${r.id}   ${r.hidden ? '[OCULTA]' : '[visível]'}   denúncias: ${r.reports}`);
    console.log(`Jogo: ${r.game_name}   nota: ${r.rating}/5`);
    console.log(`Autor: ${r.author} (id ${r.author_id})`);
    console.log(`Motivos: ${r.reasons}`);
    if (r.details) console.log(`Detalhes: ${r.details}`);
    console.log(`Texto: ${r.review_text || '(sem texto)'}`);
  }
  if (rows.length > 0) {
    console.log('------------------------------------------------------------');
    console.log(`${rows.length} review(s) com denúncias em aberto.`);
  }
}

async function arquivarUsuario(id) {
  const r = await pool.query(
    `UPDATE review_reports SET resolved = true
     WHERE kind = 'user' AND reported_user_id = $1 AND resolved = false`,
    [id]
  );
  console.log(`${r.rowCount} denúncia(s) contra o usuário ${id} marcadas como analisadas.`);
}

function parseId(value) {
  const id = Number(value);
  if (!Number.isInteger(id) || id <= 0) {
    console.log('Informe o ID da review. Ex.: node scripts/moderar.js restaurar 12');
    process.exit(1);
  }
  return id;
}

async function restaurar(id) {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const r = await client.query('UPDATE reviews SET hidden = false WHERE id = $1 RETURNING id', [id]);
    const rr = await client.query(
      'UPDATE review_reports SET resolved = true WHERE review_id = $1 AND resolved = false',
      [id]
    );
    await client.query('COMMIT');
    if (r.rowCount === 0) {
      console.log(`Review ${id} não existe.`);
    } else {
      console.log(`Review ${id} visível de novo; ${rr.rowCount} denúncia(s) marcadas como analisadas.`);
    }
  } catch (err) {
    await client.query('ROLLBACK');
    throw err;
  } finally {
    client.release();
  }
}

async function apagar(id) {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    // As denúncias ficam guardadas (com a cópia do texto), marcadas como analisadas
    await client.query(
      'UPDATE review_reports SET resolved = true WHERE review_id = $1 AND resolved = false',
      [id]
    );
    const r = await client.query(
      'DELETE FROM reviews WHERE id = $1 RETURNING game_name, user_id',
      [id]
    );
    await client.query('COMMIT');
    if (r.rowCount === 0) {
      console.log(`Review ${id} não existe.`);
    } else {
      console.log(`Review ${id} (${r.rows[0].game_name}, autor id ${r.rows[0].user_id}) apagada.`);
    }
  } catch (err) {
    await client.query('ROLLBACK');
    throw err;
  } finally {
    client.release();
  }
}

async function main() {
  const [command, arg] = process.argv.slice(2);
  if (command === 'listar') await listar();
  else if (command === 'restaurar') await restaurar(parseId(arg));
  else if (command === 'apagar') await apagar(parseId(arg));
  else if (command === 'arquivar-usuario') await arquivarUsuario(parseId(arg));
  else {
    console.log('Uso: node scripts/moderar.js listar | restaurar <id> | apagar <id> | arquivar-usuario <id>');
    process.exitCode = 1;
  }
}

main()
  .catch((err) => {
    console.error('Erro:', err.message);
    process.exitCode = 1;
  })
  .finally(() => pool.end());
