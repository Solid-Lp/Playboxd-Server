// Moderação das denúncias de reviews.
//
// Rodar na pasta backend/backend (usa o DATABASE_URL do .env):
//   node scripts/moderar.js listar            -> reviews com denúncias em aberto
//   node scripts/moderar.js restaurar <id>    -> denúncia improcedente: volta a mostrar a review
//   node scripts/moderar.js apagar <id>       -> review viola as regras: apaga a review
//
// <id> é o "ID da review" que aparece no e-mail de denúncia e na listagem.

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

  if (rows.length === 0) {
    console.log('Nenhuma denúncia em aberto.');
    return;
  }

  for (const r of rows) {
    console.log('------------------------------------------------------------');
    console.log(`ID da review: ${r.id}   ${r.hidden ? '[OCULTA]' : '[visível]'}   denúncias: ${r.reports}`);
    console.log(`Jogo: ${r.game_name}   nota: ${r.rating}/5`);
    console.log(`Autor: ${r.author} (id ${r.author_id})`);
    console.log(`Motivos: ${r.reasons}`);
    if (r.details) console.log(`Detalhes: ${r.details}`);
    console.log(`Texto: ${r.review_text || '(sem texto)'}`);
  }
  console.log('------------------------------------------------------------');
  console.log(`${rows.length} review(s) com denúncias em aberto.`);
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
  else {
    console.log('Uso: node scripts/moderar.js listar | restaurar <id> | apagar <id>');
    process.exitCode = 1;
  }
}

main()
  .catch((err) => {
    console.error('Erro:', err.message);
    process.exitCode = 1;
  })
  .finally(() => pool.end());
