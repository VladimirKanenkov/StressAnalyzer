using Microsoft.EntityFrameworkCore;
using StressAnalyzer.Infrastructure.Models;

namespace StressAnalyzer.Infrastructure;

public class AppDbContext : DbContext
{
    public AppDbContext(DbContextOptions<AppDbContext> options) : base(options) {}
    public DbSet<Calculation> Calculations => Set<Calculation>();

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        modelBuilder.Entity<Calculation>(entity =>
        {
            entity.ToTable("calculations");
            entity.HasKey(e => new { e.Id, e.CreatedAt });
            entity.Property(e => e.Id).HasColumnName("id");
            entity.Property(e => e.BeamLength).HasColumnName("beam_length").IsRequired();
            entity.Property(e => e.Force).HasColumnName("force").IsRequired();
            entity.Property(e => e.ResultStress).HasColumnName("result_stress").IsRequired(false);
            entity.Property(e => e.CreatedAt).HasColumnName("created_at");
            entity.Property(e => e.UpdatedAt).HasColumnName("updated_at");
            entity.Property(e => e.Version).HasColumnName("version");
            entity.Property(e => e.IsLatest).HasColumnName("is_latest").HasDefaultValue(true);
        });
    }
}
