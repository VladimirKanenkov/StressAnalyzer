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
            entity.HasKey(e => new { e.Id, e.CreatedAt });
            entity.Property(e => e.BeamLength).IsRequired();
            entity.Property(e => e.Force).IsRequired();
            entity.Property(e => e.ResultStress).IsRequired(false);
            entity.Property(e => e.IsLatest).HasDefaultValue(true);
        });
    }
}
