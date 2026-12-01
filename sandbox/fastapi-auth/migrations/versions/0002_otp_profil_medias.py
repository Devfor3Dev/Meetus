"""code OTP par e-mail, profil, médias et documents de vérification

Revision ID: 0002
Revises: 0001
"""
from alembic import op
import sqlalchemy as sa


revision = '0002'
down_revision = '0001'
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Le lien de confirmation est remplacé par un code à six chiffres.
    op.drop_table('email_verification_tokens')
    op.create_table('email_otps',
    sa.Column('id', sa.String(length=36), nullable=False),
    sa.Column('user_id', sa.String(length=36), nullable=False),
    sa.Column('purpose', sa.String(length=8), nullable=False),
    sa.Column('code_hash', sa.String(length=64), nullable=False),
    sa.Column('attempts', sa.Integer(), nullable=False, server_default='0'),
    sa.Column('expires_at', sa.DateTime(timezone=True), nullable=False),
    sa.Column('used_at', sa.DateTime(timezone=True), nullable=True),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('(CURRENT_TIMESTAMP)'), nullable=False),
    sa.ForeignKeyConstraint(['user_id'], ['users.id'], ondelete='CASCADE'),
    sa.PrimaryKeyConstraint('id')
    )
    op.create_index(op.f('ix_email_otps_user_id'), 'email_otps', ['user_id'], unique=False)

    with op.batch_alter_table('users') as batch:
        batch.add_column(sa.Column('gender', sa.String(length=1), nullable=True))
        batch.add_column(sa.Column('age', sa.Integer(), nullable=True))
        batch.add_column(sa.Column('filiere', sa.String(length=64), nullable=True))
        batch.add_column(sa.Column('bio', sa.String(length=500), nullable=True))
        batch.add_column(sa.Column('interests_json', sa.Text(), nullable=False, server_default='[]'))
        batch.add_column(sa.Column('profile_complete', sa.Boolean(), nullable=False, server_default='0'))
        batch.add_column(sa.Column('verification_status', sa.String(length=16), nullable=False, server_default='none'))
        batch.add_column(sa.Column('verification_deadline', sa.DateTime(timezone=True), nullable=True))

    for table, extra in (
        ('profile_media', sa.Column('kind', sa.String(length=8), nullable=False)),
        ('verification_documents', sa.Column('doc_type', sa.String(length=24), nullable=False)),
    ):
        op.create_table(table,
        sa.Column('id', sa.String(length=36), nullable=False),
        sa.Column('user_id', sa.String(length=36), nullable=False),
        extra,
        sa.Column('path', sa.String(length=300), nullable=False),
        sa.Column('content_type', sa.String(length=32), nullable=False),
        sa.Column('size', sa.Integer(), nullable=False),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('(CURRENT_TIMESTAMP)'), nullable=False),
        sa.ForeignKeyConstraint(['user_id'], ['users.id'], ondelete='CASCADE'),
        sa.PrimaryKeyConstraint('id')
        )
        op.create_index(op.f(f'ix_{table}_user_id'), table, ['user_id'], unique=False)


def downgrade() -> None:
    op.drop_index(op.f('ix_verification_documents_user_id'), table_name='verification_documents')
    op.drop_table('verification_documents')
    op.drop_index(op.f('ix_profile_media_user_id'), table_name='profile_media')
    op.drop_table('profile_media')
    with op.batch_alter_table('users') as batch:
        for column in ('verification_deadline', 'verification_status', 'profile_complete',
                       'interests_json', 'bio', 'filiere', 'age', 'gender'):
            batch.drop_column(column)
    op.drop_index(op.f('ix_email_otps_user_id'), table_name='email_otps')
    op.drop_table('email_otps')
    op.create_table('email_verification_tokens',
    sa.Column('id', sa.String(length=36), nullable=False),
    sa.Column('user_id', sa.String(length=36), nullable=False),
    sa.Column('token_hash', sa.String(length=64), nullable=False),
    sa.Column('expires_at', sa.DateTime(timezone=True), nullable=False),
    sa.Column('used_at', sa.DateTime(timezone=True), nullable=True),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('(CURRENT_TIMESTAMP)'), nullable=False),
    sa.ForeignKeyConstraint(['user_id'], ['users.id'], ondelete='CASCADE'),
    sa.PrimaryKeyConstraint('id'),
    sa.UniqueConstraint('token_hash')
    )
    op.create_index(op.f('ix_email_verification_tokens_user_id'), 'email_verification_tokens', ['user_id'], unique=False)
